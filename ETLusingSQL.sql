use warehouse dev_wh;
use database dev_dev;
use schema dev_schema;

create or replace table stg_customers(
cust_id string,
full_name string,
email string,
signup_dt string,
age string,
status string
);

-- create a file format
CREATE OR REPLACE FILE FORMAT csv_format
  TYPE = 'CSV'
  FIELD_DELIMITER = ','
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  TRIM_SPACE = TRUE
  EMPTY_FIELD_AS_NULL = TRUE
  COMPRESSION = 'AUTO';
--create internal stage and upload file using snowflake UI
  create stage csv_stage;


list @csv_stage;

 copy into stg_customers
 from @csv_stage
 file_format = csv_format;

 select * from stg_customers;

--truncate table stg_customers;

select * from table(infer_schema(LOCATION => '@csv_stage' , FILE_FORMAT => 'csv_format',FILES => 'customers.csv'));

--create target table using above INFER_SCHEMA()
create or replace table tgt_customers(
customer_id NUMBER,
name text,
email text,
signup_date date,
age number,
is_active text);

insert into tgt_customers
select
try_to_number(cust_id) as customer_id,
INITCAP(full_name) as name,
LOWER(email) as email,
TRY_TO_DATE(signup_dt)as signup_date,
TRY_TO_NUMBER(age) as age,
CASE
WHEN LOWER(status) = 'active' THEN TRUE
ELSE FALSE
END AS is_active
from stg_customers
where cust_id is not null
and full_name is not null
and email is not null
and signup_dt is not null
and age is not null;


select count(*),email from tgt_customers
group by email
having count(*)> 1;

select count(*),signup_dt from stg_customers
group by signup_dt
having count(*)> 1;

with dup as 
(select *,row_number()over (partition by cust_id order by signup_dt desc) as dup_cnt
from stg_customers
) 
select * from dup
where dup_cnt = 1;

--find duplicates

SELECT
    cust_id,
    full_name,
    email,
    signup_dt,
    age,
    status,
    ROW_NUMBER() OVER (PARTITION BY cust_id ORDER BY signup_dt DESC) AS row_num
FROM stg_customers;

with dup as (
SELECT
    cust_id,
    full_name,
    email,
    signup_dt,
    age,
    status,
    ROW_NUMBER() OVER (PARTITION BY cust_id ORDER BY signup_dt DESC) AS row_num
FROM stg_customers)
select * from dup
where row_num = 1;

--using functions
select status,count(*) from stg_customers
group by status;

select avg(age) as average_age
from stg_customers;

select avg(TRY_TO_NUMBER(age)) as average_age
from stg_customers;

select max(TRY_TO_DATE(signup_dt,'YYYY-MM-DD')) as earliersignup ,min(try_to_number(signup_dt,'YYYY-MM-DD')) currentsignup
from stg_customers;

--number of customets per year
select YEAR(TRY_TO_DATE(signup_dt))from stg_customers;

select signup_date,date_part('YEAR',signup_date) from tgt_customers;

select count(*) as num_customers,YEAR(TRY_TO_DATE(signup_dt)) as num_year from stg_customers
where TRY_TO_DATE(signup_dt) is not null
group by num_year
order by num_year;

--count null values in each column
SELECT
    SUM(CASE WHEN cust_id IS NULL THEN 1 ELSE 0 END) AS null_cust_id,
    SUM(CASE WHEN full_name IS NULL THEN 1 ELSE 0 END) AS null_full_name,
    SUM(CASE WHEN email IS NULL THEN 1 ELSE 0 END) AS null_email,
    SUM(CASE WHEN signup_dt IS NULL THEN 1 ELSE 0 END) AS null_signup_dt,
    SUM(CASE WHEN age IS NULL THEN 1 ELSE 0 END) AS null_age,
    SUM(CASE WHEN status IS NULL THEN 1 ELSE 0 END) AS null_status
FROM stg_customers;

--pivot and unpivot, count customers by status for each signup year

select YEAR(TRY_TO_DATE(signup_dt)) as eachyear,count(*), status from stg_customers
--where eachyear ='2020'
where signup_dt is not null
group by eachyear,status;

select YEAR(TRY_TO_DATE(signup_dt)) as eachyear, status from stg_customers
--where eachyear ='2020'
where signup_dt is not null;
--PIVIOT
select * from 
(
select YEAR(TRY_TO_DATE(signup_dt,'YYYY-MM-DD')) as signupyear,status from stg_customers
where signup_dt is not null
)
PIVOT (
    COUNT(status) FOR status IN ('active', 'inactive', 'pending')
) AS p;


select YEAR(TRY_TO_DATE(signup_dt)) as eachyear,count(*) from stg_customers
where eachyear in ('2021','2020','2022')
--and signup_dt is not null
and status ='active'
group by eachyear;

--unpivot


with p as (
select * from 
(
select YEAR(TRY_TO_DATE(signup_dt,'YYYY-MM-DD')) as signupyear,status from stg_customers
where signup_dt is not null
) 
PIVOT (
    COUNT(status) FOR status IN ('active', 'inactive', 'pending'))
) as p
)
select signupyear,status,total_count from p
UNPIVOT
(
total_count for status in (active, inactive, pending)
)as U;


WITH p AS (
  SELECT * FROM (
    SELECT YEAR(TRY_TO_DATE(signup_dt,'YYYY-MM-DD')) as signupyear, status 
    FROM stg_customers WHERE signup_dt IS NOT NULL
  )
  PIVOT (COUNT(status) FOR status IN ('active', 'inactive', 'pending')) AS p
)
SELECT signupyear, status, total_count 
FROM p
UNPIVOT (
  total_count FOR status IN ('ACTIVE', 'INACTIVE', 'PENDING')  -- UPPERCASE + QUOTES'
) AS U; --not working

--materialized views

-- Create a Materialized View
CREATE OR REPLACE MATERIALIZED VIEW mv_clean_customers AS
SELECT
    TRY_TO_NUMBER(cust_id) AS customer_id,
    INITCAP(full_name) AS name,
    LOWER(email) AS email,
    TRY_TO_DATE(signup_dt, 'YYYY-MM-DD') AS signup_date,
    TRY_TO_NUMBER(age) AS age,
    CASE 
        WHEN LOWER(status) = 'active' THEN TRUE ELSE FALSE
    END AS is_active
FROM stg_customers;

SELECT * FROM mv_clean_customers;

--UDF

create or replace function normalize_status(name string)
returns string
as
$$
TRIM(UPPER(name))
$$
;

select normalize_status(full_name) from stg_customers;

create or replace function is_valid_email(email string)
returns boolean
AS
$$
email Ilike '%@%.%'
--email like '%@%'
$$;

select email, is_valid_email(email) as valid_email from stg_customers;

--streams

create or replace stream stg_customers_stream
on table stg_customers
show_initial_rows = true;
--show_initial_rows = true => existing rows apprea once in the stream as if they newly inserted.
select * from stg_customers_stream;


--crete a task to process incremental data
--want to move new rows from staging to target table

create or replace task task_load_tgt_customers
warehouse = compute_wh
schedule = '5 minute'
as
insert into trg_customers
select
try_to_number(cust_id) as customer_id,
INITCAP(full_name) as name,
LOWER(email) as email,
TRY_TO_DATE(signup_dt)as signup_date,
TRY_TO_NUMBER(age) as age,
CASE
WHEN LOWER(status) = 'active' THEN TRUE
ELSE FALSE
END AS is_active
from stg_customers_stream
where METADATA$ACTION ='INSERT';

show tasks;

ALTER TASK TASK_LOAD_TGT_CUSTOMERS SUSPEND;






