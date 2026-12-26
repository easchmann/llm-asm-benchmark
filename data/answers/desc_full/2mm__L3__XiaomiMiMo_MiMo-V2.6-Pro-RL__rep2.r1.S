/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp,
 *          const double *A, const double *B,
 *          const double *C,
 *          double *D)
 *
 * Row major layout:
 *      A   : ni x nk
 *      B   : nk x nj
 *      tmp : ni x nj        (scratch, its final content is irrelevant)
 *      C   : nj x nl
 *      D   : ni x nl        (input + output)
 *
 *      tmp = A * B
 *      tmp = alpha * tmp
 *      D   = beta * D + tmp * C
 *
 * Two row oriented kernels:
 *      stage 1 : for each row i
 *                    zero tmp[i,*]
 *                    for k = 0 .. nk-1
 *                        tmp[i,*] += A[i][k] * B[k,*]
 *                    tmp[i,*] *= alpha            <-- alpha applied ONCE
 *      stage 2 : for each row i
 *                    D[i,*] *= beta
 *                    for j = 0 .. nj-1
 *                        D[i,*] += tmp[i][j] * C[j,*]
 *
 * Inner loops use AVX2 (4 doubles) at a time when the CPU/OS supports it
 * (runtime dispatch), otherwise SSE2 (2 doubles).  Both paths have scalar
 * clean-ups for the remainders.  No external calls are made.
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ----------------- prologue ----------------- */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $96, %rsp

        movq    %rdi, %r15                      /* ni  */
        movq    %rsi, %r12                      /* nj  */
        movq    %rdx, %r13                      /* nk  */
        movq    %rcx, %r14                      /* nl  */
        movq    %r8,  -80(%rbp)                 /* tmp */
        movq    %r9,  -48(%rbp)                 /* A   */
        movq    16(%rbp), %rax
        movq    %rax, -56(%rbp)                 /* B   */
        movq    24(%rbp), %rax
        movq    %rax, -64(%rbp)                 /* C   */
        movq    32(%rbp), %rax
        movq    %rax, -72(%rbp)                 /* D   */
        movsd   %xmm0, -88(%rbp)                /* alpha */
        movsd   %xmm1, -96(%rbp)                /* beta  */

        /* ----------------- AVX2 available? ----------------- */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx               /* OSXSAVE */
        jz      .Lsse
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                        /* XMM + YMM state */
        cmpl    $6, %eax
        jne     .Lsse
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lsse
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx                     /* AVX2 */
        jz      .Lsse

/* ================================================================
 *  AVX2 implementation
 *  r15 = ni   r12 = nj   r13 = nk   r14 = nl
 * ================================================================ */
.Lavx:
        vbroadcastsd -88(%rbp), %ymm7           /* alpha */
        vbroadcastsd -96(%rbp), %ymm6           /* beta  */

        /* ============ tmp = A * B ; tmp *= alpha ============ */
        xorq    %r8, %r8                        /* i = 0 */
.Lav_i:
        movq    -80(%rbp), %r9                  /* tmp base */
        movq    %r12, %rax
        imulq   %r8, %rax                       /* i * nj */
        leaq    (%r9,%rax,8), %r9               /* &tmp[i][0] */

        movq    -48(%rbp), %rbx                 /* A base */
        movq    %r13, %rax
        imulq   %r8, %rax                       /* i * nk */
        leaq    (%rbx,%rax,8), %rbx             /* &A[i][0] */

        movq    -56(%rbp), %rdx                 /* B base */

        /* --- zero the tmp row --- */
        movq    %r9, %rdi
        movq    %r12, %rcx
        xorl    %eax, %eax
        rep     stosq

        /* --- k loop --- */
        xorq    %r10, %r10                      /* k = 0 */
.Lav_k:
        vbroadcastsd (%rbx,%r10,8), %ymm0       /* A[i][k] */

        movq    %r12, %rax
        imulq   %r10, %rax                      /* k * nj */
        leaq    (%rdx,%rax,8), %rdi             /* &B[k][0] */

        movq    %r9, %rsi
        movq    %r12, %rax                      /* nj left */
.Lav_jv:
        cmpq    $4, %rax
        jb      .Lav_jt
        vmovupd (%rdi), %ymm2
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lav_jv
.Lav_jt:
        testq   %rax, %rax
        jz      .Lav_jd
.Lav_js:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%rsi), %xmm1
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jnz     .Lav_js
.Lav_jd:
        incq    %r10
        cmpq    %r13, %r10
        jb      .Lav_k

        /* --- tmp row *= alpha (single application) --- */
        movq    %r9, %rsi
        movq    %r12, %rax
.Lav_av:
        cmpq    $4, %rax
        jb      .Lav_at
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        jmp     .Lav_av
.Lav_at:
        testq   %rax, %rax
        jz      .Lav_ad
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lav_at
.Lav_ad:

        incq    %r8
        cmpq    %r15, %r8
        jb      .Lav_i

        /* ============ D = beta * D + tmp * C ============ */
        xorq    %r8, %r8                        /* i = 0 */
.Lav_i2:
        movq    -72(%rbp), %r9                  /* D base */
        movq    %r14, %rax
        imulq   %r8, %rax                       /* i * nl */
        leaq    (%r9,%rax,8), %r9               /* &D[i][0] */

        movq    -80(%rbp), %rbx                 /* tmp base */
        movq    %r12, %rax
        imulq   %r8, %rax                       /* i * nj */
        leaq    (%rbx,%rax,8), %rbx             /* &tmp[i][0] */

        movq    -64(%rbp), %rdx                 /* C base */

        /* --- D row *= beta --- */
        movq    %r9, %rsi
        movq    %r14, %rax
.Lav_sv:
        cmpq    $4, %rax
        jb      .Lav_st
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm6, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        jmp     .Lav_sv
.Lav_st:
        testq   %rax, %rax
        jz      .Lav_sd
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm6, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lav_st
.Lav_sd:

        /* --- j loop: D[i,*] += tmp[i][j] * C[j,*] --- */
        xorq    %r10, %r10
.Lav_j2:
        vbroadcastsd (%rbx,%r10,8), %ymm0       /* tmp[i][j] */

        movq    %r14, %rax
        imulq   %r10, %rax                      /* j * nl */
        leaq    (%rdx,%rax,8), %rdi             /* &C[j][0] */

        movq    %r9, %rsi
        movq    %r14, %rax
.Lav_lv:
        cmpq    $4, %rax
        jb      .Lav_lt
        vmovupd (%rdi), %ymm2
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lav_lv
.Lav_lt:
        testq   %rax, %rax
        jz      .Lav_ld
.Lav_ls:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%rsi), %xmm1
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jnz     .Lav_ls
.Lav_ld:
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lav_j2

        incq    %r8
        cmpq    %r15, %r8
        jb      .Lav_i2

        vzeroupper
        jmp     .Ldone

/* ================================================================
 *  SSE2 implementation (safe fallback for every x86-64 CPU)
 * ================================================================ */
.Lsse:
        movsd   -88(%rbp), %xmm7                /* alpha */
        movsd   -96(%rbp), %xmm6                /* beta  */

        /* ============ tmp = A * B ; tmp *= alpha ============ */
        xorq    %r8, %r8
.Lss_i:
        movq    -80(%rbp), %r9
        movq    %r12, %rax
        imulq   %r8, %rax
        leaq    (%r9,%rax,8), %r9

        movq    -48(%rbp), %rbx
        movq    %r13, %rax
        imulq   %r8, %rax
        leaq    (%rbx,%rax,8), %rbx

        movq    -56(%rbp), %rdx

        /* --- zero the tmp row --- */
        movq    %r9, %rdi
        movq    %r12, %rcx
        xorl    %eax, %eax
        rep     stosq

        /* --- k loop --- */
        xorq    %r10, %r10
.Lss_k:
        movsd   (%rbx,%r10,8), %xmm0
        unpcklpd %xmm0, %xmm0                   /* broadcast */

        movq    %r12, %rax
        imulq   %r10, %rax
        leaq    (%rdx,%rax,8), %rdi

        movq    %r9, %rsi
        movq    %r12, %rax
.Lss_jv:
        cmpq    $2, %rax
        jb      .Lss_jt
        movupd  (%rdi), %xmm2
        movupd  (%rsi), %xmm1
        mulpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rsi)
        addq    $16, %rsi
        addq    $16, %rdi
        subq    $2, %rax
        jmp     .Lss_jv
.Lss_jt:
        testq   %rax, %rax
        jz      .Lss_jd
.Lss_js:
        movsd   (%rdi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   (%rsi), %xmm1
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jnz     .Lss_js
.Lss_jd:
        incq    %r10
        cmpq    %r13, %r10
        jb      .Lss_k

        /* --- tmp row *= alpha (single application) --- */
        movq    %r9, %rsi
        movq    %r12, %rax
.Lss_av:
        cmpq    $2, %rax
        jb      .Lss_at
        movupd  (%rsi), %xmm1
        mulpd   %xmm7, %xmm1
        movupd  %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax
        jmp     .Lss_av
.Lss_at:
        testq   %rax, %rax
        jz      .Lss_ad
        movsd   (%rsi), %xmm1
        mulsd   %xmm7, %xmm1
        movsd   %xmm1, (%rsi)
.Lss_ad:

        incq    %r8
        cmpq    %r15, %r8
        jb      .Lss_i

        /* ============ D = beta * D + tmp * C ============ */
        xorq    %r8, %r8
.Lss_i2:
        movq    -72(%rbp), %r9
        movq    %r14, %rax
        imulq   %r8, %rax
        leaq    (%r9,%rax,8), %r9

        movq    -80(%rbp), %rbx
        movq    %r12, %rax
        imulq   %r8, %rax
        leaq    (%rbx,%rax,8), %rbx

        movq    -64(%rbp), %rdx

        /* --- D row *= beta --- */
        movq    %r9, %rsi
        movq    %r14, %rax
.Lss_sv:
        cmpq    $2, %rax
        jb      .Lss_st
        movupd  (%rsi), %xmm1
        mulpd   %xmm6, %xmm1
        movupd  %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax
        jmp     .Lss_sv
.Lss_st:
        testq   %rax, %rax
        jz      .Lss_sd
        movsd   (%rsi), %xmm1
        mulsd   %xmm6, %xmm1
        movsd   %xmm1, (%rsi)
.Lss_sd:

        /* --- j loop --- */
        xorq    %r10, %r10
.Lss_j2:
        movsd   (%rbx,%r10,8), %xmm0
        unpcklpd %xmm0, %xmm0

        movq    %r14, %rax
        imulq   %r10, %rax
        leaq    (%rdx,%rax,8), %rdi

        movq    %r9, %rsi
        movq    %r14, %rax
.Lss_lv:
        cmpq    $2, %rax
        jb      .Lss_lt
        movupd  (%rdi), %xmm2
        movupd  (%rsi), %xmm1
        mulpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rsi)
        addq    $16, %rsi
        addq    $16, %rdi
        subq    $2, %rax
        jmp     .Lss_lv
.Lss_lt:
        testq   %rax, %rax
        jz      .Lss_ld
.Lss_ls:
        movsd   (%rdi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   (%rsi), %xmm1
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jnz     .Lss_ls
.Lss_ld:
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lss_j2

        incq    %r8
        cmpq    %r15, %r8
        jb      .Lss_i2

/* ================================================================
 *  epilogue
 * ================================================================ */
.Ldone:
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
