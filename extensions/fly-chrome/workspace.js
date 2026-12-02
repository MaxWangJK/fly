import {DesktopFilesShortcut} from './desktop-files.js';
import {mountBrowserPreferences} from './browser-preferences.js';
import {WorkspaceLayout} from './workspace-layout.js';
import {WorkspaceBusiness} from './workspace-business.js';
import {QuickTools} from './quick-tools.js';
import {BusinessActions} from './business-actions.js';
import { labels } from './bridge.js';

const config = {
  customers: { title: 'Customers', titleField: 'name', details: ['company_name', 'country', 'status'], searchable: true },
  followups: { title: 'Customer follow-ups', titleField: 'name', details: ['company_name', 'next_follow_up_date'], searchable: true },
  orders: { searchable:true, title: 'Orders', titleField: 'order_number', details: ['status', 'delivery_date'] },
  tasks: { title: 'Tasks', titleField: 'title', details: ['status', 'due_date'], searchable: true },
  today: { title: 'Today’s tasks', titleField: 'title', details: ['priority', 'due_date'], searchable: true },
  files: { title: 'File library', titleField: 'name', details: ['mime_type', 'file_size'], searchable: true },
};
const errors = {
  ...labels,
  scope_required: 'Enable the corresponding read permission in Fly Desktop.',
  browser_unpaired: 'Pair this browser from Connection.',
  invalid_request: 'This request could not be read.',
};
const dashboard = document.querySelector('#dashboard');
const layout=new WorkspaceLayout(dashboard);
const workspaceBusiness=new WorkspaceBusiness({changed:()=>{if(activeView==='home')renderOverview();else refreshRecords?.();}});
document.querySelector('#edit-layout').addEventListener('click',()=>layout.open());
document.querySelectorAll('[data-view-link]').forEach(button=>button.addEventListener('click',()=>document.querySelector(`[data-view="${button.dataset.viewLink}"]`).click()));
const records = document.querySelector('#records');
const drawer = document.querySelector('#drawer');
const bridge = document.querySelector('#bridge');
mountBrowserPreferences(bridge);
const connection = document.querySelector('#connection');
const date = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium' });
let generation = 0;
let activeView = 'home';
let refreshRecords;
let filePicker;
let quickTools;
let captureActions;

function element(tag, value, className) {
  const node = document.createElement(tag);
  if (value !== undefined) node.textContent = value;
  if (className) node.className = className;
  return node;
}

async function read(view, query, offset, limit, status=null) {
  try {
    return await chrome.runtime.sendMessage({ op: 'workspace', data: { view, query, offset, limit,...(status?{status}:{}) } })
      ?? { state: 'host_disconnected' };
  } catch {
    return { state: 'host_disconnected' };
  }
}

function detail(field, value) {
  if (typeof value === 'number' && field === 'file_size') {
    return new Intl.NumberFormat(undefined, { style: 'unit', unit: 'kilobyte', maximumFractionDigits: 1 }).format(value / 1024);
  }
  if (typeof value === 'number' && (field.endsWith('_date') || field.endsWith('_at'))) {
    const instant = new Date(value * 1000);
    return Number.isFinite(instant.getTime()) ? date.format(instant) : '';
  }
  return typeof value === 'string' ? value : '';
}

function renderRows(list, view, items) {
  const options = config[view];
  list.replaceChildren(...items.map(item => {
    const row = element('li');
    const kind=['customers','followups'].includes(view)?'customers':['tasks','today'].includes(view)?'tasks':view==='orders'?'orders':null;
    const title=element(kind?'button':'span',item[options.titleField]||'Untitled');
    if(kind){title.className='record-title';title.addEventListener('click',()=>workspaceBusiness.open(kind,item.id));}
    row.append(title);
    const summary = options.details.map(key => detail(key, item[key])).filter(Boolean).join(' · ');
    if (summary) row.append(element('small', summary));
    return row;
  }));
}

async function renderOverview() {
  const run = ++generation;
  document.querySelector('#files-items').replaceChildren();
  document.querySelector('#files-total').textContent = '↗';
  document.querySelector('#files-status').textContent = navigator.language.startsWith('zh')?'在桌面文件库直接拖拽文件':'Drag files from the desktop library';
  for (const view of ['followups', 'today','orders']) {
    document.querySelector(`#${view}-items`).replaceChildren();
    document.querySelector(`#${view}-total`).textContent = '—';
    document.querySelector(`#${view}-status`).textContent = 'Loading…';
  }
  await Promise.all(['followups', 'today','orders'].map(async view => {
    const answer = await read(view, '', 0, 3);
    if (run !== generation) return;
    const status = document.querySelector(`#${view}-status`);
    status.textContent = answer.state === 'ready'
      ? (answer.data.items.length ? '' : 'Nothing due.')
      : (errors[answer.state] ?? 'Could not load this view.');
    if (answer.state === 'ready') {
      document.querySelector(`#${view}-total`).textContent = answer.data.total.toLocaleString();
      renderRows(document.querySelector(`#${view}-items`), view, answer.data.items);
    }
  }));
}

function openView(view, container, includeHeading) {
  const { title, searchable } = config[view];
  const controls = element('form', undefined, 'record-controls');
  const search = element('input');
  search.type = 'search';
  search.maxLength = 120;
  search.placeholder = `Search ${title.toLowerCase()}`;
  search.setAttribute('aria-label', search.placeholder);
  if (searchable) controls.append(search, element('button', 'Search'));
  const orderStatus=element('select');
  if(view==='orders'){orderStatus.setAttribute('aria-label','Order status / 订单状态');for(const [id,name]of [['','All statuses / 全部状态'],['order-awaiting-deposit','Awaiting payment / 待付款'],['order-production','In production / 生产中'],['order-awaiting-shipment','Awaiting shipment / 待发货'],['order-shipped','Shipped / 已发货'],['order-completed','Completed / 已完成'],['order-cancelled','Cancelled / 已取消']]){const option=element('option',name);option.value=id;orderStatus.append(option);}controls.append(orderStatus);orderStatus.addEventListener('change',()=>load(0));}
  const status = element('p');
  status.setAttribute('role', 'status');
  const list = element('ul');
  const previous = element('button', 'Previous page');
  const next = element('button', 'Next page');
  previous.disabled = next.disabled = true;
  const pagination = element('div', undefined, 'record-controls');
  pagination.append(previous, next);
  container.replaceChildren(...(includeHeading ? [element('h2', title)] : []), ...(searchable ? [controls] : []), status, list, pagination);
  const kind=['customers','followups'].includes(view)?'customers':['tasks','today'].includes(view)?'tasks':view==='orders'?'orders':null;
  if(kind){const add=element('button',kind==='customers'?'＋ New customer / 新建客户':kind==='orders'?'＋ New order / 新建订单':'＋ New task / 新建任务');add.type='button';add.className='new-record';add.addEventListener('click',()=>workspaceBusiness.open(kind));container.insertBefore(add,status);}
  let requestId = 0, query = '', offset = 0, nextOffset = null;
  async function load(target) {
    const id = ++requestId;
    previous.disabled = next.disabled = true;
    status.textContent = 'Loading…';
    const answer = await read(view, query, target, 20,view==='orders'?orderStatus.value:null);
    if (id !== requestId || !list.isConnected) return;
    if (answer.state !== 'ready') {
      if (['scope_required', 'browser_unpaired'].includes(answer.state)) {
        list.replaceChildren();
        nextOffset = null;
        offset = 0;
      }
      status.textContent = errors[answer.state] ?? 'Could not load this view.';
    } else {
      const { items, total } = answer.data;
      offset = target;
      nextOffset = answer.data.nextOffset;
      renderRows(list, view, items);
      status.textContent = items.length ? `${offset + 1}–${offset + items.length} of ${total}` : 'No records found.';
    }
    previous.disabled = offset === 0;
    next.disabled = nextOffset === null;
  }
  controls.addEventListener('submit', event => {
    event.preventDefault();
    query = search.value.trim();
    offset = 0;
    nextOffset = null;
    list.replaceChildren();
    load(0);
  });
  previous.addEventListener('click', () => load(Math.max(0, offset - 20)));
  next.addEventListener('click', () => load(nextOffset));
  load(0);
  return () => load(offset);
}

document.querySelector('#today-date').textContent = date.format(new Date());
document.querySelectorAll('[data-view]').forEach(button => {
  button.addEventListener('click', () => {
    filePicker?.destroy();filePicker=null;
    quickTools?.destroy();quickTools=null;
    captureActions?.destroy();captureActions=null;
    activeView = button.dataset.view;
    document.querySelector('[aria-current="page"]').removeAttribute('aria-current');
    button.setAttribute('aria-current', 'page');
    dashboard.hidden = activeView !== 'home';
    records.hidden = activeView === 'home';
    if (activeView === 'home') {
      records.replaceChildren();
      renderOverview();
    } else {
      generation++;
      dashboard.querySelectorAll('ul').forEach(list => list.replaceChildren());
      if(activeView==='capture'){captureActions=new BusinessActions(records,{capture:true});refreshRecords=undefined;}
      else if(activeView==='tools'){quickTools=new QuickTools(records);refreshRecords=undefined;}
      else if(activeView==='files'){filePicker=new DesktopFilesShortcut(records);refreshRecords=undefined;}else refreshRecords = openView(activeView, records, true);
    }
  });
});
document.querySelectorAll('[data-open]').forEach(button => button.addEventListener('click', () => {
  const view = button.dataset.open;
  if(view==='files'){new DesktopFilesShortcut(document.querySelector('#drawer-content'));document.querySelector('#drawer-title').textContent='Fly files';drawer.showModal();return;}
  document.querySelector('#drawer-title').textContent = config[view].title;
  openView(view, document.querySelector('#drawer-content'), false);
  drawer.showModal();
}));
drawer.addEventListener('close', () => document.querySelector('#drawer-content').replaceChildren());
connection.addEventListener('click', () => bridge.showModal());
document.addEventListener('fly:bridge', event => {
  connection.textContent = event.detail?.state === 'connected' ? 'Fly connected' : 'Connection';
  workspaceBusiness.connection(event.detail);
  if(event.detail?.state==='connected'&&event.detail.workspacePreferences===1)layout.load();
  if (activeView === 'home') renderOverview();
  else refreshRecords?.();
});
