<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'

type DemoApp = {
  id: number
  name: string
  seller: string
  bundleId: string
  version: string
  size: string
  color: string
  mark: string
}

const DOWNLOAD_URL = 'https://example.com/downloads/IPAHelper.dmg'

const demoApps: DemoApp[] = [
  {
    id: 1,
    name: 'Canvas Notes',
    seller: 'North Studio',
    bundleId: 'com.north.canvas',
    version: '4.8.2',
    size: '86.4 MB',
    color: '#5178e5',
    mark: 'C',
  },
  {
    id: 2,
    name: 'Focus Timer',
    seller: 'Quiet Work',
    bundleId: 'co.quiet.focus',
    version: '2.3.0',
    size: '34.1 MB',
    color: '#e56a5d',
    mark: 'F',
  },
  {
    id: 3,
    name: 'Paper Trail',
    seller: 'Field Office',
    bundleId: 'io.field.papertrail',
    version: '7.1.4',
    size: '112.8 MB',
    color: '#2f9b78',
    mark: 'P',
  },
]

const query = ref('')
const selectedId = ref(1)
const downloadState = ref<'idle' | 'downloading' | 'done'>('idle')
const progress = ref(0)
const mobileMenuOpen = ref(false)
let progressTimer: number | undefined
let completionTimer: number | undefined

const filteredApps = computed(() => {
  const keyword = query.value.trim().toLowerCase()
  if (!keyword) return demoApps
  return demoApps.filter((app) => `${app.name} ${app.seller}`.toLowerCase().includes(keyword))
})

const selectedApp = computed(() => demoApps.find((app) => app.id === selectedId.value) ?? demoApps[0])

watch(filteredApps, (apps) => {
  if (apps.length && !apps.some((app) => app.id === selectedId.value)) {
    selectedId.value = apps[0].id
  }
})

watch(selectedId, () => {
  resetDownload()
})

function resetDownload() {
  if (progressTimer !== undefined) window.clearInterval(progressTimer)
  if (completionTimer !== undefined) window.clearTimeout(completionTimer)
  progressTimer = undefined
  completionTimer = undefined
  progress.value = 0
  downloadState.value = 'idle'
}

function simulateDownload() {
  if (downloadState.value !== 'idle') {
    resetDownload()
    return
  }

  downloadState.value = 'downloading'
  progress.value = 12
  progressTimer = window.setInterval(() => {
    progress.value = Math.min(progress.value + 11, 100)
    if (progress.value === 100) {
      if (progressTimer !== undefined) window.clearInterval(progressTimer)
      progressTimer = undefined
      completionTimer = window.setTimeout(() => {
        completionTimer = undefined
        downloadState.value = 'done'
      }, 220)
    }
  }, 140)
}

function closeMobileMenu() {
  mobileMenuOpen.value = false
}

onBeforeUnmount(() => {
  if (progressTimer !== undefined) window.clearInterval(progressTimer)
  if (completionTimer !== undefined) window.clearTimeout(completionTimer)
})
</script>

<template>
  <div class="site-shell">
    <header class="site-header">
      <a class="brand" href="#top" aria-label="IPAHelper 首页">
        <span class="brand-mark" aria-hidden="true">
          <img src="/app-icon.png" alt="" />
        </span>
        <span>IPAHelper</span>
      </a>

      <button
        class="menu-button"
        type="button"
        :aria-expanded="mobileMenuOpen"
        aria-controls="site-nav"
        :aria-label="mobileMenuOpen ? '关闭导航' : '打开导航'"
        @click="mobileMenuOpen = !mobileMenuOpen"
      >
        <span></span>
        <span></span>
      </button>

      <nav id="site-nav" class="site-nav" :class="{ 'is-open': mobileMenuOpen }">
        <a href="#features" @click="closeMobileMenu">功能</a>
        <a href="#workflow" @click="closeMobileMenu">使用流程</a>
        <a href="#requirements" @click="closeMobileMenu">下载</a>
        <a class="nav-download" :href="DOWNLOAD_URL" @click="closeMobileMenu">
          下载 macOS 版
        </a>
      </nav>
    </header>

    <main id="top">
      <section class="hero section-wrap">
        <div class="hero-copy">
          <div class="eyebrow">
            <span class="eyebrow-dot"></span>
            为 macOS 原生打造
          </div>
          <h1>
            <span>把 App Store 应用，</span>
            <span>保存到你的 Mac。</span>
          </h1>
          <p class="hero-lead">
            登录 Apple Account，找到你有权访问的应用，然后将 IPA 直接保存到 Downloads。路径清晰，没有多余步骤。
          </p>

          <div class="hero-actions">
            <a class="button button-primary" :href="DOWNLOAD_URL">
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M12 3v12m0 0 4.5-4.5M12 15l-4.5-4.5M5 21h14" />
              </svg>
              下载 macOS 版
            </a>
            <a class="button button-secondary" href="#workflow">查看使用方式</a>
          </div>

          <div class="hero-meta" aria-label="产品特点">
            <span>macOS 14+</span>
            <span>本地保存</span>
          </div>
        </div>

        <div class="product-stage" aria-label="IPAHelper 产品界面演示">
          <div class="window-shadow"></div>
          <div class="app-window">
            <div class="window-titlebar">
              <div class="traffic-lights" aria-hidden="true">
                <span class="traffic-red"></span>
                <span class="traffic-yellow"></span>
                <span class="traffic-green"></span>
              </div>
              <span class="window-title">IPAHelper</span>
              <span class="account-chip">
                <span class="account-dot"></span>
                Signed in
              </span>
            </div>

            <div class="app-content">
              <aside class="app-sidebar">
                <label class="demo-search">
                  <svg viewBox="0 0 24 24" aria-hidden="true">
                    <circle cx="10.5" cy="10.5" r="5.5" />
                    <path d="m15 15 4 4" />
                  </svg>
                  <input v-model="query" type="search" aria-label="搜索示例应用" placeholder="Search apps" />
                </label>

                <div class="platform-tabs" aria-label="平台">
                  <span class="active">iPhone</span>
                  <span>iPad</span>
                  <span>TV</span>
                </div>

                <div class="result-label">SEARCH RESULTS</div>
                <div v-if="filteredApps.length" class="app-list">
                  <button
                    v-for="app in filteredApps"
                    :key="app.id"
                    class="app-list-item"
                    :class="{ active: selectedId === app.id }"
                    type="button"
                    @click="selectedId = app.id"
                  >
                    <span class="mini-app-icon" :style="{ backgroundColor: app.color }">{{ app.mark }}</span>
                    <span>
                      <strong>{{ app.name }}</strong>
                      <small>{{ app.seller }}</small>
                    </span>
                  </button>
                </div>
                <div v-else class="empty-results">No apps found</div>
              </aside>

              <section class="app-detail">
                <div class="detail-head">
                  <span class="large-app-icon" :style="{ backgroundColor: selectedApp.color }">
                    <i></i>
                    {{ selectedApp.mark }}
                  </span>
                  <span class="detail-identity">
                    <strong>{{ selectedApp.name }}</strong>
                    <small>{{ selectedApp.seller }}</small>
                    <code>{{ selectedApp.bundleId }}</code>
                  </span>
                </div>

                <div class="metadata-row">
                  <span>
                    <small>VERSION</small>
                    <strong>{{ selectedApp.version }}</strong>
                  </span>
                  <span>
                    <small>SIZE</small>
                    <strong>{{ selectedApp.size }}</strong>
                  </span>
                  <span>
                    <small>PRICE</small>
                    <strong>Free</strong>
                  </span>
                </div>

                <div class="download-panel" :class="{ complete: downloadState === 'done' }">
                  <div class="download-copy">
                    <span class="download-icon" aria-hidden="true">
                      <svg v-if="downloadState !== 'done'" viewBox="0 0 24 24">
                        <path d="M12 4v11m0 0 4-4m-4 4-4-4M5 20h14" />
                      </svg>
                      <svg v-else viewBox="0 0 24 24">
                        <path d="m6 12 4 4 8-9" />
                      </svg>
                    </span>
                    <span>
                      <strong>{{ downloadState === 'done' ? 'Saved to Downloads' : 'Download this IPA' }}</strong>
                      <small>
                        {{
                          downloadState === 'done'
                            ? `${selectedApp.bundleId}.ipa`
                            : 'Request from Apple and save locally.'
                        }}
                      </small>
                    </span>
                  </div>

                  <button class="demo-download" type="button" @click="simulateDownload">
                    {{
                      downloadState === 'downloading'
                        ? `${progress}%`
                        : downloadState === 'done'
                          ? 'Show in Finder'
                          : 'Download IPA'
                    }}
                  </button>

                  <div v-if="downloadState === 'downloading'" class="progress-track" aria-hidden="true">
                    <span :style="{ width: `${progress}%` }"></span>
                  </div>
                </div>
              </section>
            </div>

            <div class="status-bar">
              <span><i></i>{{ downloadState === 'done' ? 'Download complete' : 'Ready' }}</span>
            </div>
          </div>
          <div class="stage-caption">
            <span class="caption-line"></span>
            界面交互演示
          </div>
        </div>
      </section>

      <section id="features" class="features section-wrap">
        <div class="section-intro">
          <p class="section-kicker">功能</p>
          <h2>归档需要的，刚刚好。</h2>
          <p>每个界面只回答一个问题：登录、查找，然后下载。</p>
        </div>

        <div class="feature-grid">
          <article class="feature-card feature-card-wide">
            <div class="feature-icon blue">
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M4 17.5a4 4 0 0 1 1.4-7.8A6.5 6.5 0 0 1 18 8.5a4.5 4.5 0 0 1 .5 9H4Z" />
                <path d="M12 11v8m0 0 3-3m-3 3-3-3" />
              </svg>
            </div>
            <div>
              <h3>直接向 Apple 请求</h3>
              <p>应用搜索与下载请求直接连接 Apple 的 App Store 服务，不经过第三方文件中转。</p>
            </div>
            <div class="connection-line" aria-hidden="true">
              <span class="connection-source">App Store</span>
              <span class="moving-packet"></span>
              <span class="connection-target">Downloads</span>
            </div>
          </article>

          <article class="feature-card">
            <div class="feature-icon violet">
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <rect x="5" y="10" width="14" height="10" rx="3" />
                <path d="M8 10V7a4 4 0 0 1 8 0v3M12 14v2" />
              </svg>
            </div>
            <h3>Keychain 安全存储</h3>
            <p>账号凭据保存在 macOS Keychain 中，并支持 Apple 的六位数双重认证流程。</p>
          </article>

          <article class="feature-card">
            <div class="feature-icon green">
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <circle cx="10" cy="10" r="5" />
                <path d="m14 14 5 5M4 20h6" />
              </svg>
            </div>
            <h3>快速定位应用</h3>
            <p>按名称或关键词搜索 iPhone、iPad 与 Apple TV 应用，并查看版本、Bundle ID 与价格。</p>
          </article>

          <article class="feature-card feature-card-wide local-card">
            <div>
              <div class="feature-icon orange">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <path d="M3 7.5h7l2 2h9v9.5H3Z" />
                  <path d="M8 14h8M12 11v6" />
                </svg>
              </div>
              <h3>文件留在你的 Mac</h3>
              <p>下载完成后，IPA 自动保存到 Downloads。你可以立即在 Finder 中定位，继续整理或分析。</p>
            </div>
            <div class="finder-card" aria-hidden="true">
              <span class="finder-icon">
                <span></span>
              </span>
              <span>
                <strong>com.example.app.ipa</strong>
                <small>Downloads · just now</small>
              </span>
              <svg viewBox="0 0 24 24"><path d="m9 5 7 7-7 7" /></svg>
            </div>
          </article>
        </div>
      </section>

      <section id="workflow" class="workflow-section">
        <div class="section-wrap">
          <div class="section-intro workflow-intro">
            <p class="section-kicker">使用流程</p>
            <h2>从登录到归档，只有三步。</h2>
          </div>

          <ol class="workflow-list">
            <li>
              <span class="step-number">01</span>
              <div class="step-icon">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <circle cx="12" cy="8" r="4" />
                  <path d="M5 21a7 7 0 0 1 14 0" />
                </svg>
              </div>
              <div>
                <h3>登录 Apple Account</h3>
                <p>使用账户密码登录。如收到可信设备提示，允许登录并输入最新的六位验证码。</p>
              </div>
            </li>
            <li>
              <span class="step-number">02</span>
              <div class="step-icon">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <circle cx="10" cy="10" r="6" />
                  <path d="m15 15 5 5" />
                </svg>
              </div>
              <div>
                <h3>搜索并确认应用</h3>
                <p>选择平台，搜索应用。确认版本、Bundle ID 和授权状态后再继续。</p>
              </div>
            </li>
            <li>
              <span class="step-number">03</span>
              <div class="step-icon">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <path d="M4 6h6l2 2h8v11H4Z" />
                  <path d="M12 10v6m0 0 3-3m-3 3-3-3" />
                </svg>
              </div>
              <div>
                <h3>下载到本地</h3>
                <p>IPA 保存到 Downloads。免费应用可按需获取 license，付费应用需事先购买。</p>
              </div>
            </li>
          </ol>
        </div>
      </section>

      <section id="requirements" class="download-section section-wrap">
        <div class="download-card">
          <div class="download-card-copy">
            <div class="download-app-line">
              <span class="download-app-icon" aria-hidden="true">
                <img src="/app-icon.png" alt="" />
              </span>
              <span class="download-app-name">
                <strong>IPAHelper</strong>
                <small>for macOS</small>
              </span>
              <span class="release-badge">0.1 Preview</span>
            </div>

            <h2>开始你的本地归档。</h2>
            <p>安装后登录 Apple Account，搜索你有权访问的应用，再将 IPA 保存到自己的 Mac。</p>

            <div class="download-actions">
              <a class="button button-primary download-primary" :href="DOWNLOAD_URL">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <path d="M12 3v12m0 0 4.5-4.5M12 15l-4.5-4.5M5 21h14" />
                </svg>
                下载 macOS 版
              </a>
              <span>Universal 安装包</span>
            </div>
          </div>

          <aside class="release-panel" aria-label="下载版本信息">
            <div class="release-file">
              <span class="dmg-icon" aria-hidden="true">
                <svg viewBox="0 0 32 38">
                  <path d="M5 1h14l8 8v28H5Z" />
                  <path d="M19 1v8h8M16 14v12m0 0 4-4m-4 4-4-4M11 31h10" />
                </svg>
              </span>
              <span class="release-file-name">
                <strong>IPAHelper.dmg</strong>
                <small>macOS installer</small>
              </span>
              <span class="release-ready"><i></i>Ready</span>
            </div>

            <dl class="requirements-list">
              <div>
                <dt>系统</dt>
                <dd>macOS 14 Sonoma 或更高</dd>
              </div>
              <div>
                <dt>架构</dt>
                <dd>Apple Silicon / Intel</dd>
              </div>
              <div>
                <dt>登录</dt>
                <dd>启用中的 Apple Account</dd>
              </div>
            </dl>

            <p class="keychain-note">
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M12 3 5 6v5c0 4.6 2.8 8.2 7 10 4.2-1.8 7-5.4 7-10V6Z" />
                <path d="m9 12 2 2 4-4" />
              </svg>
              账户凭据保存在 macOS Keychain 中
            </p>
          </aside>
        </div>
      </section>
    </main>

    <footer class="site-footer section-wrap">
      <a class="brand footer-brand" href="#top">
        <span class="brand-mark" aria-hidden="true">
          <img src="/app-icon.png" alt="" />
        </span>
        <span>IPAHelper</span>
      </a>
      <p>请仅归档你有权访问的应用。IPAHelper 与 Apple Inc. 无关联。</p>
      <span>© 2026 IPAHelper</span>
    </footer>
  </div>
</template>
