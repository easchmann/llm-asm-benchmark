# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B)*(C*D) using E and F as scratch:
#   Phase 1: E = A*B  (ni x nj, inner dim nk)
#   Phase 2: F = C*D  (nj x nl, inner dim nm)
#   Phase 3: G = E*F  (ni x nl, inner dim nj)
#
# GNU assembler, AT&T syntax, System V x86-64. AVX (+AVX2 broadcast), no AVX-512,
# no calls. All innermost loops are "axpy" style: broadcast one scalar, then a
# unit-stride vector sweep (floor(dim/4) x vmovupd) plus a scalar 8-byte tail,
# so nothing is ever read/written past the end of a row.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rax                    # extra slot: stash ni for phase 3
    mov  %rdi, (%rsp)            # save ni (rbx will be used as a loop counter)
    mov  %rdi, %rbx              # rbx = ni (phase-1 i counter)
    mov  %rsi, %rbp              # rbp = nj
    mov  %rcx, %r11              # r11 = nl
    mov  %r8,  %r12              # r12 = nm
    mov  %r9,  %r15              # r15 = E base
    vpxor %xmm4, %xmm4, %xmm4    # ymm4 = 0 for zeroing rows

# Stack args after 7 pushes (56 bytes):  A@64  B@72  F@80  C@88  D@96  G@104

# ===================== Phase 1: E = A*B =====================
    mov  %rdx, %r10              # r10 = nk (k-loop bound)
    mov  %rbp, %rax
    shr  $2, %rax
    mov  %rax, %r13              # r13 = floor(nj/4)
    mov  %rbp, %rax
    and  $3, %rax
    mov  %rax, %r14              # r14 = nj & 3
    mov  64(%rsp), %r9           # r9 walks A sequentially (+8 per element)
    mov  72(%rsp), %r8           # r8 = B base
    mov  %r15, %rdi              # rdi = current E row start

.Lp1_i:
    # zero the nj elements of E row i
    mov  %rdi, %rcx
    mov  %r13, %rax
    test %rax, %rax
    jz   .Lp1_zt
.Lp1_zv:
    vmovupd %ymm4, (%rcx)
    add  $32, %rcx
    dec  %rax
    jnz  .Lp1_zv
.Lp1_zt:
    mov  %r14, %rax
    test %rax, %rax
    jz   .Lp1_kinit
.Lp1_ztl:
    vmovsd %xmm4, (%rcx)
    add  $8, %rcx
    dec  %rax
    jnz  .Lp1_ztl

.Lp1_kinit:
    mov  %r10, %rdx              # k counter = nk
    mov  %r8,  %rsi              # rsi = current B row (B base)
.Lp1_kloop:
    vbroadcastsd (%r9), %ymm0    # ymm0 = A[i][k]
    add  $8, %r9
    mov  %rdi, %rcx              # rcx = sweep pointer over E row
    mov  %r13, %rax
    test %rax, %rax
    jz   .Lp1_kt
.Lp1_kv:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rcx), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    add  $32, %rsi
    add  $32, %rcx
    dec  %rax
    jnz  .Lp1_kv
.Lp1_kt:
    mov  %r14, %rax
    test %rax, %rax
    jz   .Lp1_knext
.Lp1_ktl:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2
    vaddsd (%rcx), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add  $8, %rsi
    add  $8, %rcx
    dec  %rax
    jnz  .Lp1_ktl
.Lp1_knext:
    dec  %rdx
    jnz  .Lp1_kloop              # (sweep already advanced rsi by 8*nj)
    lea  (%rdi,%rbp,8), %rdi     # next E row
    dec  %rbx
    jnz  .Lp1_i

# ===================== Phase 2: F = C*D =====================
    mov  80(%rsp), %r10          # r10 = F base (kept for phase 3)
    mov  88(%rsp), %r9           # r9 walks C sequentially (+8 per element)
    mov  96(%rsp), %r8           # r8 = D base
    mov  %r11, %rax
    shr  $2, %rax
    mov  %rax, %r13              # r13 = floor(nl/4)
    mov  %r11, %rax
    and  $3, %rax
    mov  %rax, %r14              # r14 = nl & 3
    mov  %r10, %rdi              # rdi = current F row start
    mov  %rbp, %rdx              # j counter = nj

.Lp2_j:
    # zero the nl elements of F row j
    mov  %rdi, %rcx
    mov  %r13, %rax
    test %rax, %rax
    jz   .Lp2_zt
.Lp2_zv:
    vmovupd %ymm4, (%rcx)
    add  $32, %rcx
    dec  %rax
    jnz  .Lp2_zv
.Lp2_zt:
    mov  %r14, %rax
    test %rax, %rax
    jz   .Lp2_minit
.Lp2_ztl:
    vmovsd %xmm4, (%rcx)
    add  $8, %rcx
    dec  %rax
    jnz  .Lp2_ztl

.Lp2_minit:
    mov  %r8,  %rsi              # rsi = current D row (D base)
    mov  %r12, %rbx              # m counter = nm
.Lp2_mloop:
    vbroadcastsd (%r9), %ymm0    # ymm0 = C[j][m]
    add  $8, %r9
    mov  %rdi, %rcx              # rcx = sweep pointer over F row j
    mov  %r13, %rax
    test %rax, %rax
    jz   .Lp2_mt
.Lp2_mv:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rcx), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    add  $32, %rsi
    add  $32, %rcx
    dec  %rax
    jnz  .Lp2_mv
.Lp2_mt:
    mov  %r14, %rax
    test %rax, %rax
    jz   .Lp2_mnext
.Lp2_mtl:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2
    vaddsd (%rcx), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add  $8, %rsi
    add  $8, %rcx
    dec  %rax
    jnz  .Lp2_mtl
.Lp2_mnext:
    dec  %rbx
    jnz  .Lp2_mloop              # (sweep already advanced rsi by 8*nl)
    lea  (%rdi,%r11,8), %rdi     # next F row
    dec  %rdx
    jnz  .Lp2_j

# ===================== Phase 3: G = E*F =====================
    mov  104(%rsp), %r12         # r12 = G base
    mov  (%rsp), %rbx            # restore ni
    mov  %r11, %rax
    shr  $2, %rax
    mov  %rax, %r13              # r13 = floor(nl/4)
    mov  %r11, %rax
    and  $3, %rax
    mov  %rax, %r14              # r14 = nl & 3
    mov  %r15, %r9               # r9 walks E sequentially (all ni*nj elements)
    mov  %r12, %rdi              # rdi = current G row start

.Lp3_i:
    # zero the nl elements of G row i
    mov  %rdi, %rcx
    mov  %r13, %rax
    test %rax, %rax
    jz   .Lp3_zt
.Lp3_zv:
    vmovupd %ymm4, (%rcx)
    add  $32, %rcx
    dec  %rax
    jnz  .Lp3_zv
.Lp3_zt:
    mov  %r14, %rax
    test %rax, %rax
    jz   .Lp3_jinit
.Lp3_ztl:
    vmovsd %xmm4, (%rcx)
    add  $8, %rcx
    dec  %rax
    jnz  .Lp3_ztl

.Lp3_jinit:
    mov  %r10, %r8               # r8 = current F row (F base)
    mov  %rbp, %rdx              # j counter = nj
.Lp3_jloop:
    vbroadcastsd (%r9), %ymm0    # ymm0 = E[i][j]
    add  $8, %r9
    mov  %rdi, %rcx              # rcx = sweep pointer over G row
    mov  %r13, %rax
    test %rax, %rax
    jz   .Lp3_t
.Lp3_v:
    vmovupd (%r8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd (%rcx), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    add  $32, %r8
    add  $32, %rcx
    dec  %rax
    jnz  .Lp3_v
.Lp3_t:
    mov  %r14, %rax
    test %rax, %rax
    jz   .Lp3_jnext
.Lp3_tl:
    vmovsd (%r8), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2
    vaddsd (%rcx), %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add  $8, %r8
    add  $8, %rcx
    dec  %rax
    jnz  .Lp3_tl
.Lp3_jnext:
    dec  %rdx
    jnz  .Lp3_jloop              # (sweep already advanced r8 by 8*nl)
    lea  (%rdi,%r11,8), %rdi     # next G row
    dec  %rbx
    jnz  .Lp3_i

    vzeroupper
    pop  %rax
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size mm3, . - mm3
