# mm3: computes E = A*B, F = C*D, G = E*F using saxpy-form loops.
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
# AVX/AVX2 (256-bit, no AVX-512), no calls.

    .text
    .globl mm3
    .type  mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $56, %rsp

    # --- sizes ---
    movq  %rdi, %rbp          # rbp = ni
    movq  %rsi, %r15          # r15 = nj
    movq  %rdx, %r13          # r13 = nk
    movq  %rcx, %r12          # r12 = nl
    movq  %r8,  %r14          # r14 = nm

    # --- pointers ---
    # stack args after 6 pushes + 56: A=112, B=120, F=128, C=136, D=144, G=152
    movq  112(%rsp), %rbx     # rbx = A (persistent base pointer)
    movq  %r9, 0(%rsp)        # [rsp+0]  = E
    movq  120(%rsp), %rax
    movq  %rax, 8(%rsp)       # [rsp+8]  = B
    movq  128(%rsp), %rax
    movq  %rax, 16(%rsp)      # [rsp+16] = F
    movq  136(%rsp), %rax
    movq  %rax, 24(%rsp)      # [rsp+24] = C
    movq  144(%rsp), %rax
    movq  %rax, 32(%rsp)      # [rsp+32] = D
    movq  152(%rsp), %rax
    movq  %rax, 40(%rsp)      # [rsp+40] = G

    # [rsp+48] = current output row base (per phase)

# =========================================================
# Phase 1: E = A * B   (ni x nj), k over nk
# =========================================================
    xorl  %r10d, %r10d        # i = 0
.Lp1_i:
    # EROW = E + 8*i*nj
    movq  %r10, %r9
    imulq %r15, %r9
    shlq  $3, %r9
    addq  0(%rsp), %r9
    movq  %r9, 48(%rsp)
    movq  %r9, %rdi

    # zero row (length nj), vector part
    vpxor  %xmm0, %xmm0, %xmm0
    movq   %r15, %rcx
    shrq   $2, %rcx
    testq  %rcx, %rcx
    jz     .Lp1_zt
.Lp1_zv:
    vmovupd %ymm0, (%rdi)
    addq   $32, %rdi
    decq   %rcx
    jnz    .Lp1_zv
.Lp1_zt:
    # zero row tail (nj & 3)
    movq   %r15, %rcx
    andq   $3, %rcx
    jz     .Lp1_k
.Lp1_ztl:
    vmovsd %xmm0, (%rdi)
    addq   $8, %rdi
    decq   %rcx
    jnz    .Lp1_ztl
.Lp1_k:
    # AROW = A + 8*i*nk
    movq  %r10, %r9
    imulq %r13, %r9
    shlq  $3, %r9
    addq  %rbx, %r9
    movq  %r9, %rdx           # rdx = AROW, advance 8 per k
    movq  8(%rsp), %rax       # rax = BROW, advance 8*nj per k
    movq  %r13, %r11
.Lp1_kl:
    vbroadcastsd (%rdx), %ymm0  # ymm0 = broadcast AROW[k] (AVX2 scalar broadcast)
    addq  $8, %rdx
    movq  48(%rsp), %rdi      # rdi = EROW
    movq  %rax, %rsi          # rsi = BROW[k]
    movq  %r15, %rcx
    shrq  $2, %rcx
    testq %rcx, %rcx
    jz    .Lp1_t
.Lp1_v:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq  $32, %rsi
    addq  $32, %rdi
    decq  %rcx
    jnz   .Lp1_v
.Lp1_t:
    movq  %r15, %rcx
    andq  $3, %rcx
    jz    .Lp1_kn
.Lp1_tl:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq  $8, %rsi
    addq  $8, %rdi
    decq  %rcx
    jnz   .Lp1_tl
.Lp1_kn:
    leaq  (%rax,%r15,8), %rax
    decq  %r11
    jnz   .Lp1_kl
.Lp1_in:
    incq  %r10
    cmpq  %rbp, %r10
    jb    .Lp1_i

# =========================================================
# Phase 2: F = C * D   (nj x nl), k over nm
# =========================================================
    xorl  %r10d, %r10d
.Lp2_i:
    # FROW = F + 8*i*nl
    movq  %r10, %r9
    imulq %r12, %r9
    shlq  $3, %r9
    addq  16(%rsp), %r9
    movq  %r9, 48(%rsp)
    movq  %r9, %rdi

    vpxor  %xmm0, %xmm0, %xmm0
    movq   %r12, %rcx
    shrq   $2, %rcx
    testq  %rcx, %rcx
    jz     .Lp2_zt
.Lp2_zv:
    vmovupd %ymm0, (%rdi)
    addq   $32, %rdi
    decq   %rcx
    jnz    .Lp2_zv
.Lp2_zt:
    movq   %r12, %rcx
    andq   $3, %rcx
    jz     .Lp2_k
.Lp2_ztl:
    vmovsd %xmm0, (%rdi)
    addq   $8, %rdi
    decq   %rcx
    jnz    .Lp2_ztl
.Lp2_k:
    # CROW = C + 8*i*nm
    movq  %r10, %r9
    imulq %r14, %r9
    shlq  $3, %r9
    addq  24(%rsp), %r9
    movq  %r9, %rdx           # rdx = CROW, advance 8 per k
    movq  32(%rsp), %rax      # rax = DROW, advance 8*nl per k
    movq  %r14, %r11
.Lp2_kl:
    vbroadcastsd (%rdx), %ymm0  # ymm0 = broadcast CROW[k]
    addq  $8, %rdx
    movq  48(%rsp), %rdi      # rdi = FROW
    movq  %rax, %rsi          # rsi = DROW[k]
    movq  %r12, %rcx
    shrq  $2, %rcx
    testq %rcx, %rcx
    jz    .Lp2_t
.Lp2_v:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq  $32, %rsi
    addq  $32, %rdi
    decq  %rcx
    jnz   .Lp2_v
.Lp2_t:
    movq  %r12, %rcx
    andq  $3, %rcx
    jz    .Lp2_kn
.Lp2_tl:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq  $8, %rsi
    addq  $8, %rdi
    decq  %rcx
    jnz   .Lp2_tl
.Lp2_kn:
    leaq  (%rax,%r12,8), %rax
    decq  %r11
    jnz   .Lp2_kl
.Lp2_in:
    incq  %r10
    cmpq  %r15, %r10
    jb    .Lp2_i

# =========================================================
# Phase 3: G = E * F   (ni x nl), k over nj
# =========================================================
    xorl  %r10d, %r10d
.Lp3_i:
    # GROW = G + 8*i*nl
    movq  %r10, %r9
    imulq %r12, %r9
    shlq  $3, %r9
    addq  40(%rsp), %r9
    movq  %r9, 48(%rsp)
    movq  %r9, %rdi

    vpxor  %xmm0, %xmm0, %xmm0
    movq   %r12, %rcx
    shrq   $2, %rcx
    testq  %rcx, %rcx
    jz     .Lp3_zt
.Lp3_zv:
    vmovupd %ymm0, (%rdi)
    addq   $32, %rdi
    decq   %rcx
    jnz    .Lp3_zv
.Lp3_zt:
    movq   %r12, %rcx
    andq   $3, %rcx
    jz     .Lp3_k
.Lp3_ztl:
    vmovsd %xmm0, (%rdi)
    addq   $8, %rdi
    decq   %rcx
    jnz    .Lp3_ztl
.Lp3_k:
    # EROW = E + 8*i*nj
    movq  %r10, %r9
    imulq %r15, %r9
    shlq  $3, %r9
    addq  0(%rsp), %r9
    movq  %r9, %rdx           # rdx = EROW, advance 8 per k
    movq  16(%rsp), %rax      # rax = FROW, advance 8*nl per k
    movq  %r15, %r11
.Lp3_kl:
    vbroadcastsd (%rdx), %ymm0  # ymm0 = broadcast EROW[k]
    addq  $8, %rdx
    movq  48(%rsp), %rdi      # rdi = GROW
    movq  %rax, %rsi          # rsi = FROW[k]
    movq  %r12, %rcx
    shrq  $2, %rcx
    testq %rcx, %rcx
    jz    .Lp3_t
.Lp3_v:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq  $32, %rsi
    addq  $32, %rdi
    decq  %rcx
    jnz   .Lp3_v
.Lp3_t:
    movq  %r12, %rcx
    andq  $3, %rcx
    jz    .Lp3_kn
.Lp3_tl:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq  $8, %rsi
    addq  $8, %rdi
    decq  %rcx
    jnz   .Lp3_tl
.Lp3_kn:
    leaq  (%rax,%r12,8), %rax
    decq  %r11
    jnz   .Lp3_kl
.Lp3_in:
    incq  %r10
    cmpq  %rbp, %r10
    jb    .Lp3_i

    # epilogue
    addq  $56, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    vzeroupper
    ret

    .size mm3, .-mm3
