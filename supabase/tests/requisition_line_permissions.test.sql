begin;
select plan(19);

insert into public.tenants(id,slug,name_en)
values('99999999-0000-4000-8000-000000000001','line-permission-test','Line Permission Test'),
      ('99999999-0000-4000-8000-000000000002','line-permission-other','Other Tenant');
insert into auth.users(id,email,aud,role)
select ('99999999-0000-4000-8000-' || lpad(n::text,12,'0'))::uuid,
       'line-role-' || n || '@permissions.local', 'authenticated','authenticated'
from generate_series(11,17) n;
insert into public.profiles(id,tenant_id,full_name,role,is_active)
values
('99999999-0000-4000-8000-000000000011','99999999-0000-4000-8000-000000000001','Requester','PHARMACY_MANAGER',true),
('99999999-0000-4000-8000-000000000012','99999999-0000-4000-8000-000000000001','Other Pharmacy','PHARMACY_MANAGER',true),
('99999999-0000-4000-8000-000000000013','99999999-0000-4000-8000-000000000001','Warehouse','WAREHOUSE_MANAGER',true),
('99999999-0000-4000-8000-000000000014','99999999-0000-4000-8000-000000000001','Dispatcher','DISPATCHER',true),
('99999999-0000-4000-8000-000000000015','99999999-0000-4000-8000-000000000001','Driver','DRIVER',true),
('99999999-0000-4000-8000-000000000016','99999999-0000-4000-8000-000000000001','Analyst','ANALYST',true),
('99999999-0000-4000-8000-000000000017','99999999-0000-4000-8000-000000000001','Distributor','DISTRIBUTOR',true);
insert into public.facilities(id,tenant_id,code,name_en,name_ar,kind)
values('99999999-0000-4000-8000-000000000021','99999999-0000-4000-8000-000000000001','PH','Pharmacy','صيدلية','PHARMACY');
insert into public.products(id,tenant_id,sku,name_en,name_ar,form,strength,pack_size,uom,shelf_life_months)
values
('99999999-0000-4000-8000-000000000031','99999999-0000-4000-8000-000000000001','P-1','One','واحد','TABLET','10',1,'BOX',24),
('99999999-0000-4000-8000-000000000032','99999999-0000-4000-8000-000000000001','P-2','Two','اثنان','TABLET','20',1,'BOX',24),
('99999999-0000-4000-8000-000000000033','99999999-0000-4000-8000-000000000002','P-FOREIGN','Foreign','غريب','TABLET','30',1,'BOX',24),
('99999999-0000-4000-8000-000000000034','99999999-0000-4000-8000-000000000001','P-INACTIVE','Inactive','غير فعال','TABLET','40',1,'BOX',24);
update public.products set is_active = false where id = '99999999-0000-4000-8000-000000000034';
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000011';
set local request.jwt.claims='{"sub":"99999999-0000-4000-8000-000000000011","aal":"aal1"}';
insert into public.requisitions(id,tenant_id,code,facility_id,status,requested_by)
values
('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000001','REQ-001','99999999-0000-4000-8000-000000000021','DRAFT','99999999-0000-4000-8000-000000000011'),
('99999999-0000-4000-8000-000000000042','99999999-0000-4000-8000-000000000001','REQ-002','99999999-0000-4000-8000-000000000021','DRAFT','99999999-0000-4000-8000-000000000013');
set local role authenticated;
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000011';
set local request.jwt.claims='{"sub":"99999999-0000-4000-8000-000000000011","aal":"aal1"}';
select lives_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000031',2)$$,
  'the requester can add to their own draft'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000012';
select throws_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  '42501',null,'another pharmacy manager cannot add to the requester draft'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000013';
select throws_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  '42501',null,'warehouse approval does not authorize rewriting another requester draft'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000014';
select throws_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  '42501',null,'a dispatcher cannot add request lines'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000015';
select throws_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  '42501',null,'a driver cannot add request lines'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000016';
select throws_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  '42501',null,'an analyst cannot add request lines'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000017';
select throws_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  '42501',null,'a distributor cannot add request lines'
);
select is(
  (select count(*) from public.requisition_lines where requisition_id='99999999-0000-4000-8000-000000000041'),
  1::bigint,'the requester draft is unchanged by all rejected writes'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000013';
select lives_ok(
  $$select api.add_requisition_line('99999999-0000-4000-8000-000000000042','99999999-0000-4000-8000-000000000031',2)$$,
  'a warehouse manager can still add to their own draft'
);

-- The table API must enforce the same ownership as the RPC.
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000012';
select throws_ok(
  $$insert into public.requisition_lines (requisition_id, product_id, qty_requested)
    values ('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  '42501', null, 'another pharmacy manager cannot insert a line directly'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000015';
select lives_ok(
  $$update public.requisition_lines set qty_requested = 99
    where requisition_id = '99999999-0000-4000-8000-000000000041'$$,
  'a driver direct update is filtered by RLS'
);
select lives_ok(
  $$delete from public.requisition_lines
    where requisition_id = '99999999-0000-4000-8000-000000000041'$$,
  'a driver direct delete is filtered by RLS'
);
select is(
  (select qty_requested from public.requisition_lines
   where requisition_id = '99999999-0000-4000-8000-000000000041'),
  2, 'the requester line is untouched by direct driver writes'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000012';
select lives_ok(
  $$update public.requisitions
    set requested_by = '99999999-0000-4000-8000-000000000012'
    where id = '99999999-0000-4000-8000-000000000041'$$,
  'another manager direct owner rewrite is filtered by RLS'
);
select is(
  (select requested_by from public.requisitions
   where id = '99999999-0000-4000-8000-000000000041'),
  '99999999-0000-4000-8000-000000000011'::uuid,
  'the requester ownership is unchanged'
);
set local request.jwt.claim.sub='99999999-0000-4000-8000-000000000011';
select throws_ok(
  $$update public.requisitions
    set requested_by = '99999999-0000-4000-8000-000000000012'
    where id = '99999999-0000-4000-8000-000000000041'$$,
  '42501', null, 'the owner cannot hand their draft to someone else'
);
select lives_ok(
  $$insert into public.requisition_lines (requisition_id, product_id, qty_requested)
    values ('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000032',3)$$,
  'the requester can still add a line directly to their own draft'
);
select throws_ok(
  $$insert into public.requisition_lines (requisition_id, product_id, qty_requested)
    values ('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000033',1)$$,
  '42501', null, 'a line cannot reference another tenant product'
);
select throws_ok(
  $$insert into public.requisition_lines (requisition_id, product_id, qty_requested)
    values ('99999999-0000-4000-8000-000000000041','99999999-0000-4000-8000-000000000034',1)$$,
  '42501', null, 'a line cannot reference an inactive product'
);
select * from finish();
rollback;
