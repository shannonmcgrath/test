"select a.*,
        case when credit_duplicate_ein=0 then 1
            when multi_business_contact_information=0 then 1
            when duplicate_ssn_bad_for_multiple_businesses=0 then 1
            when duplicate_domain_bad_for_multiple_businesses=0 then 1
        else 0 end as duplicity_reject,
        case when missing_mandatory_data_source=0 then 1
            when yodlee_new_yodlee_account=0 then 1
            when unable_to_obtain_credit_report=0 then 1
            when yodlee_insufficient_data=0 then 1
            when yodlee_insufficient_average_credit_transactions=0 then 1
            when yodlee_insufficient_credit_transactions=0 then 1
            when no_business_name=0 then 1
        else 0 end as data_reject,
        case when yodlee_multi_account_too_many_alternative_lenders=0 then 1 
            when yodlee_multi_account_too_many_nsfs_charges=0 then 1
            when yodlee_multi_account_has_nsf_debit_from_an_alternative_lender=0 then 1
            when too_much_inquiries_in_credit_report=0 then 1
            when yodlee_multi_account_alternative_lenders_credit_sum_is_too_high=0 then 1
        else 0 end as credit_reject,
    
        b.final_status,
        case when  first_approved_credit_limit>0 then 'h. Approved'
            when data_reject=1 then 'a. Data'
            when duplicity_reject=1 then 'b. Duplicity'
            when credit_reject=1 then 'c. Credit'
            when final_status='failed' then 'd. MCA or Bankruptcy'
            when policy_type_onboarding ilike '%decline%'  then 'e. FICO Too Low'
            when ifnull(model_decision,0)=0 then 'f. Model Reject'
            
            else 'g. Other Rejection'
            end as reject_Reason,
        bucket,
        orig_cl,
        rev,
        model_decision,
        policy_type_onboarding,
        fico_onboarding,
        context
    from
        
(SELECT
    fbbid,
    MAX(CASE WHEN rule.value:name::string = 'credit_duplicate_ein' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS credit_duplicate_ein,
    MAX(CASE WHEN rule.value:name::string = 'multi_business_contact_information' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS multi_business_contact_information,
      MAX(CASE WHEN rule.value:name::string = 'missing_mandatory_data_source' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS missing_mandatory_data_source,
    MAX(CASE WHEN rule.value:name::string = 'yodlee_new_yodlee_account' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_new_yodlee_account,
    MAX(CASE WHEN rule.value:name::string = 'yodlee_multi_account_too_many_alternative_lenders' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_multi_account_too_many_alternative_lenders,
      MAX(CASE WHEN rule.value:name::string = 'duplicate_ssn_bad_for_multiple_businesses' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS duplicate_ssn_bad_for_multiple_businesses,
    MAX(CASE WHEN rule.value:name::string = 'yodlee_multi_account_too_many_nsfs_charges' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_multi_account_too_many_nsfs_charges,
    MAX(CASE WHEN rule.value:name::string = 'duplicate_domain_bad_for_multiple_businesses' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS duplicate_domain_bad_for_multiple_businesses,
      MAX(CASE WHEN rule.value:name::string = 'fico_score_too_low' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS fico_score_too_low,
       MAX(CASE WHEN rule.value:name::string = 'unable_to_obtain_credit_report' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS unable_to_obtain_credit_report,
      MAX(CASE WHEN rule.value:name::string = 'yodlee_insufficient_data' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_insufficient_data,
      MAX(CASE WHEN rule.value:name::string = 'yodlee_multi_account_has_nsf_debit_from_an_alternative_lender' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_multi_account_has_nsf_debit_from_an_alternative_lender,
       MAX(CASE WHEN rule.value:name::string = 'yodlee_insufficient_average_credit_transactions' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_insufficient_average_credit_transactions,    
        MAX(CASE WHEN rule.value:name::string = 'yodlee_insufficient_credit_transactions' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_insufficient_credit_transactions,
           MAX(CASE WHEN rule.value:name::string = 'too_much_inquiries_in_credit_report' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS too_much_inquiries_in_credit_report,
        MAX(CASE WHEN rule.value:name::string = 'yodlee_multi_account_alternative_lenders_credit_sum_is_too_high' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS yodlee_multi_account_alternative_lenders_credit_sum_is_too_high,
           MAX(CASE WHEN rule.value:name::string = 'no_business_name' 
             THEN IFF(rule.value:result::string = 'passed', 1, 0) ELSE 0 END) AS no_business_name,

FROM (select a.fbbid, operational_rules_breakdown
from cdc_v2.rules_engine.rules_set_results a
left join bi.public.customers_Data b
on a.fbbid=b.fbbid
where rules_set_name ilike '%post_fi'
),
     LATERAL FLATTEN(input => operational_rules_breakdown) rule
GROUP BY 1) a
left join (select a.fbbid, final_status, rank()over(partition by a.fbbid order by created_time desc) as run_time
from cdc_v2.rules_engine.rules_set_results a
left join bi.public.customers_Data b
on a.fbbid=b.fbbid
where rules_set_name  in ('direct_draw_onboarding_credit', 'invoice_onboarding_credit')
and registration_flow_completed_time>'2025-6-1'
)b
on a.fbbid =b.fbbid
and b.run_time=1
left join (select fbbid,first_approved_time,registration_flow_completed_time,fico_onboarding, registration_campaign_source from bi.public.customers_Data) x
on a.fbbid=x.fbbid
left join (select fj.fbbid,   
            coalesce(b.FIRST_APPROVED_ALIGNED_BUCKET,current_aligned_bucket) bucket,
            parse_json(C.MODEL_DECISION_BREAKDOWN):""original_credit"" as orig_cl,
             parse_json(fj.result_data_in_json):""fi_v12_multiple_account_m3_avg_monthly_income""*12 as rev,
             
            MODEL_DECISION,
            policy_type_onboarding,
            context,
            d.first_approved_credit_limit,
            rank()over(partition by fj.fbbid order by fj.created_time desc) as run_time
from cdc_v2.risk.FEATURES_JOBS FJ  
 LEFT JOIN BI.PUBLIC.CUSTOMERS_rt_dATA B
 ON FJ.FBBID =B.FBBID
  LEFT JOIN BI.PUBLIC.CUSTOMERS_dATA d
 ON FJ.FBBID =d.FBBID
 LEFT JOIN CDC_v2.RISK.MODEL_sCORES C
 ON FJ.FBBID=C.FBBID
 AND FJ.TASK_ID=C.TASK_ID
 where d.registration_flow_completed_time>='2024-1-1'
and context in ('IOCR','DOCR','DDPQ')) d
on a.fbbid =d.fbbid
and d.run_time=1
where registration_flow_completed_time>='2025-9-9'
;





;

"
