/*
 * mm2 — 2MM kernel (two chained double-precision matrix products), x86-64,
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 *
 * void mm2(long ni, long nk, ...)
 *   tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]          (tmp: ni x nj)
 *   D[i][j]   = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]  (D:   ni x nl)
 *
 * All matrices row-major, runtime sizes (>= 1), no aliasing.
 * Uses only AVX/AVX2 (no FMA, no AVX-512).  Register mapping:
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
 *   r8=tmp, r9=A (SysV); stack args: B@8, C@16, D@24 (pre-prologue).
 */
    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp                  /* spill area: 0:C  8:D  16:nl */

    movq %rdi, %r12                 /* ni */
    movq %rsi, %r13                 /* nj */
    movq %rdx, %r14                 /* nk */
    movq %rcx, 16(%rsp)             /* nl -> stack */
    movq %r8,  %rbx                 /* tmp */
    movq %r9,  %rbp                 /* A */
    movq 80(%rsp), %r8              /* B (7th argument) */
    movq 88(%rsp), %rax
    movq %rax, (%rsp)               /* C (8th argument) -> stack */
    movq 96(%rsp), %rax
    movq %rax, 8(%rsp)              /* D (9th argument) -> stack */

    vmovaps %xmm0, %xmm15           /* alpha, scalar */
    vbroadcastsd %xmm0, %ymm15      /* alpha, all lanes */
    vmovaps %xmm1, %xmm14           /* beta, scalar */

    movq %r13, %rax
    shlq $3, %rax                   /* tmp row size in bytes = 8*nj */

/* ================= Stage 1: tmp = alpha * (A*B) ================== */
    movq %rbp, %rdi                 /* current &A[i][0] (walks whole A) */
    movq %rbx, %rdx                 /* current tmp row base */
    xorl %r10d, %r10d               /* i = 0 */
    .p2align 4
.Ls1_row:
    movq %r8, %rcx                  /* current &B[k][0] (auto-advances) */
    /* ---- zero tmp row ---- */
    movq %rdx, %r11
    vxorpd %ymm2, %ymm2, %ymm2
    movq %r13, %r9
    shrq $2, %r9
    jz .Lz_t
.Lz_v:
    vmovupd %ymm2, (%r11)
    addq $32, %r11
    decq %r9
    jne .Lz_v
.Lz_t:
    movl %r13d, %r9d
    andl $3, %r9d
    jz .Lz_d
.Lz_s:
    vmovsd %xmm2, (%r11)
    addq $8, %r11
    decl %r9d
    jne .Lz_s
.Lz_d:
    /* ---- k loop: row of tmp += A[i][k] * row k of B ---- */
    movq %r14, %r15                 /* k = nk */
    .p2align 4
.Ls1_k:
    vbroadcastsd (%rdi), %ymm0      /* broadcast A[i][k] */
    addq $8, %rdi
    movq %rdx, %rsi                 /* pT = start of tmp row */
    movq %r13, %r9
    shrq $4, %r9
    jz .Lk1_b8
.Lk1_v16:
    vmulpd (%rcx), %ymm0, %ymm2
    vaddpd (%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    vmulpd 32(%rcx), %ymm0, %ymm3
    vaddpd 32(%rsi), %ymm3, %ymm3
    vmovupd %ymm3, 32(%rsi)
    vmulpd 64(%rcx), %ymm0, %ymm4
    vaddpd 64(%rsi), %ymm4, %ymm4
    vmovupd %ymm4, 64(%rsi)
    vmulpd 96(%rcx), %ymm0, %ymm5
    vaddpd 96(%rsi), %ymm5, %ymm5
    vmovupd %ymm5, 96(%rsi)
    addq $128, %rcx
    addq $128, %rsi
    decq %r9
    jne .Lk1_v16
.Lk1_b8:
    movq %r13, %r9
    andq $15, %r9
    shrq $3, %r9
    jz .Lk1_b4
.Lk1_v8:
    vmulpd (%rcx), %ymm0, %ymm2
    vaddpd (%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    vmulpd 32(%rcx), %ymm0, %ymm3
    vaddpd 32(%rsi), %ymm3, %ymm3
    vmovupd %ymm3, 32(%rsi)
    addq $64, %rcx
    addq $64, %rsi
    decq %r9
    jne .Lk1_v8
.Lk1_b4:
    testb $4, %r13b
    jz .Lk1_sc
    vmulpd (%rcx), %ymm0, %ymm2
    vaddpd (%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rcx
    addq $32, %rsi
.Lk1_sc:
    movl %r13d, %r9d
    andl $3, %r9d
    jz .Lk1_end
.Lk1_scl:
    vmulsd (%rcx), %xmm0, %xmm2
    vaddsd (%rsi), %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rcx
    addq $8, %rsi
    decl %r9d
    jne .Lk1_scl
.Lk1_end:
    decq %r15
    jne .Ls1_k
    /* ---- multiply tmp row by alpha ---- */
    movq %rdx, %r11
    movq %r13, %r9
    shrq $3, %r9
    jz .La_b4
.La_v8:
    vmovupd (%r11), %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    vmovupd 32(%r11), %ymm3
    vmulpd %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, 32(%r11)
    addq $64, %r11
    decq %r9
    jne .La_v8
.La_b4:
    testb $4, %r13b
    jz .La_sc
    vmovupd (%r11), %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq $32, %r11
.La_sc:
    movl %r13d, %r9d
    andl $3, %r9d
    jz .La_d
.La_scl:
    vmovsd (%r11), %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd %xmm2, (%r11)
    addq $8, %r11
    decl %r9d
    jne .La_scl
.La_d:
    addq %rax, %rdx                 /* advance to next tmp row */
    incq %r10
    cmpq %r12, %r10
    jb .Ls1_row

/* ================= Stage 2: D = beta*D + tmp*C =================== */
    movq (%rsp), %r9                /* C */
    movq 8(%rsp), %r11              /* D */
    movq 16(%rsp), %r15             /* nl */
    movq %r15, %rbp
    shlq $3, %rbp                   /* C/D row size in bytes = 8*nl */
    vbroadcastsd %xmm14, %ymm1      /* beta, all lanes */
    movq %r11, %rdi                 /* current D row base */
    movq %rbx, %rdx                 /* current &tmp[i][0] (walks tmp) */
    xorl %r10d, %r10d               /* i = 0 */
    .p2align 4
.Ls2_row:
    movq %r9, %rcx                  /* current &C[k][0] (auto-advances) */
    /* ---- D row *= beta ---- */
    movq %rdi, %rsi
    movq %r15, %r8
    shrq $3, %r8
    jz .Lb_b4
.Lb_v8:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    vmovupd 32(%rsi), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rsi)
    addq $64, %rsi
    decq %r8
    jne .Lb_v8
.Lb_b4:
    testb $4, %r15b
    jz .Lb_sc
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
.Lb_sc:
    movl %r15d, %r8d
    andl $3, %r8d
    jz .Lb_d
.Lb_scl:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm14, %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decl %r8d
    jne .Lb_scl
.Lb_d:
    /* ---- k loop over tmp row / rows of C ---- */
    movq %r13, %r14                 /* k = nj */
    .p2align 4
.Ls2_k:
    vbroadcastsd (%rdx), %ymm0      /* broadcast tmp[i][k] */
    addq $8, %rdx
    movq %rdi, %rsi                 /* pD = start of D row */
    movq %r15, %r8
    shrq $4, %r8
    jz .Lk2_b8
.Lk2_v16:
    vmulpd (%rcx), %ymm0, %ymm2
    vaddpd (%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    vmulpd 32(%rcx), %ymm0, %ymm3
    vaddpd 32(%rsi), %ymm3, %ymm3
    vmovupd %ymm3, 32(%rsi)
    vmulpd 64(%rcx), %ymm0, %ymm4
    vaddpd 64(%rsi), %ymm4, %ymm4
    vmovupd %ymm4, 64(%rsi)
    vmulpd 96(%rcx), %ymm0, %ymm5
    vaddpd 96(%rsi), %ymm5, %ymm5
    vmovupd %ymm5, 96(%rsi)
    addq $128, %rcx
    addq $128, %rsi
    decq %r8
    jne .Lk2_v16
.Lk2_b8:
    movq %r15, %r8
    andq $15, %r8
    shrq $3, %r8
    jz .Lk2_b4
.Lk2_v8:
    vmulpd (%rcx), %ymm0, %ymm2
    vaddpd (%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    vmulpd 32(%rcx), %ymm0, %ymm3
    vaddpd 32(%rsi), %ymm3, %ymm3
    vmovupd %ymm3, 32(%rsi)
    addq $64, %rcx
    addq $64, %rsi
    decq %r8
    jne .Lk2_v8
.Lk2_b4:
    testb $4, %r15b
    jz .Lk2_sc
    vmulpd (%rcx), %ymm0, %ymm2
    vaddpd (%rsi), %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rcx
    addq $32, %rsi
.Lk2_sc:
    movl %r15d, %r8d
    andl $3, %r8d
    jz .Lk2_end
.Lk2_scl:
    vmulsd (%rcx), %xmm0, %xmm2
    vaddsd (%rsi), %xmm2, %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rcx
    addq $8, %rsi
    decl %r8d
    jne .Lk2_scl
.Lk2_end:
    decq %r14
    jne .Ls2_k
    addq %rbp, %rdi                 /* advance to next D row */
    incq %r10
    cmpq %r12, %r10
    jb .Ls2_row

    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
