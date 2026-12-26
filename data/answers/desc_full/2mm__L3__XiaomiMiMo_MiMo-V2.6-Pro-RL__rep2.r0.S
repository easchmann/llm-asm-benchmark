/*
 *  mm2:
 *      D = beta * D + (alpha * (A*B)) * C
 *
 *  Layout (row major):
 *      A   : ni x nk,   B  : nk x nj
 *      tmp : ni x nj (scratch)
 *      C   : nj x nl,   D  : ni x nl   (D is read and written)
 *
 *  Small outline of the implementation (both stages are cache friendly and
 *  fully vectorised):
 *      stage 1:  tmp = 0
 *                for i:  for k: tmp[i,:] += A[i][k] * B[k,:]
 *                        tmp[i,:] *= alpha
 *      stage 2:  for i:  D[i,:] *= beta
 *                        for j: D[i,:] += tmp[i][j] * C[j,:]
 *
 *  Inner loops run with AVX2 (4 doubles) when the CPU/OS support it, and with
 *  SSE2 (2 doubles) otherwise (runtime dispatch, no external calls).
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ---------------- prologue / argument spill ---------------- */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $96, %rsp

        movq    %rdi, %r15              /* ni    */
        movq    %rsi, %r12              /* nj    */
        movq    %rdx, %r13              /* nk    */
        movq    %rcx, %r14              /* nl    */
        movq    %r9, -48(%rbp)          /* A     */
        movq    %r8, -80(%rbp)          /* tmp   */
        movq    16(%rbp), %rax
        movq    %rax, -56(%rbp)         /* B     */
        movq    24(%rbp), %rax
        movq    %rax, -64(%rbp)         /* C     */
        movq    32(%rbp), %rax
        movq    %rax, -72(%rbp)         /* D     */
        movsd   %xmm0, -88(%rbp)        /* alpha */
        movsd   %xmm1, -96(%rbp)        /* beta  */

        /* ---------------- AVX2 available ? ---------------- */
        movl    $1, %eax
        cpuid
        testl   $0x08000000, %ecx       /* OSXSAVE */
        jz      .Lsse
        xorl    %ecx, %ecx
        xgetbv                          /* EDX:EAX = XCR0 */
        andl    $6, %eax                /* XMM + YMM state enabled? */
        cmpl    $6, %eax
        jne     .Lsse
        xorl    %eax, %eax
        cpuid
        cmpl    $7, %eax
        jb      .Lsse
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $0x20, %ebx             /* AVX2 */
        jz      .Lsse

/* =================================================================
 *   AVX2 (4 doubles wide) implementation
 * =================================================================
 *   r12=nj  r13=nk  r14=nl  r15=ni
 *   r8 = i   r10 = k/j   r9 = current output row base
 *   r11 = scratch   rdx = B/C base   rbx = A/tmp row base
 */
.Lavx:
        vbroadcastsd -88(%rbp), %ymm7   /* alpha */
        vbroadcastsd -96(%rbp), %ymm6   /* beta  */

        /* ============ tmp = A * B ; tmp *= alpha ============ */
        xorq    %r8, %r8                        /* i = 0 */
.Lav_i:
        movq    -80(%rbp), %r9                  /* tmp base */
        movq    %r12, %rax
        imulq   %r8, %rax
        shlq    $3, %rax
        addq    %rax, %r9                       /* &tmp[i][0] */

        movq    -48(%rbp), %rbx                 /* A base */
        movq    %r13, %rcx
        imulq   %r8, %rcx
        shlq    $3, %rcx
        addq    %rcx, %rbx                      /* &A[i][0] */

        movq    -56(%rbp), %rdx                 /* B base */

        /* --- zero tmp row --- */
        vpxor   %ymm5, %ymm5, %ymm5
        movq    %r9, %rsi
        movq    %r12, %rax
.Lav_zv:
        cmpq    $8, %rax
        jb      .Lav_zt
        vmovupd %ymm5, (%rsi)
        vmovupd %ymm5, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rax
        jmp     .Lav_zv
.Lav_zt:
        cmpq    $4, %rax
        jb      .Lav_zs
        vmovupd %ymm5, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
.Lav_zs:
        testq   %rax, %rax
        jz      .Lav_zd
.Lav_zsl:
        vmovsd  %xmm5, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lav_zsl
.Lav_zd:

        /* --- k loop: tmp[i,:] += A[i][k] * B[k,:] --- */
        xorq    %r10, %r10                      /* k = 0 */
.Lav_k:
        vbroadcastsd (%rbx,%r10,8), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0             /* alpha * A[i][k] */

        movq    %r12, %rax
        imulq   %r10, %rax                      /* k * nj */
        leaq    (%rdx,%rax,8), %rdi             /* &B[k][0] */

        movq    %r9, %rsi
        movq    %r12, %rax                      /* nj */
.Lav_jv:
        cmpq    $8, %rax
        jb      .Lav_jend
        vmovupd (%rsi), %ymm1
        vmovupd (%rdi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd 32(%rdi), %ymm4
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %rax
        jmp     .Lav_jv
.Lav_jend:
        cmpq    $4, %rax
        jb      .Lav_js
        vmovupd (%rsi), %ymm1
        vmovupd (%rdi), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax
.Lav_js:
        testq   %rax, %rax
        jz      .Lav_jd
.Lav_jsl:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%rsi), %xmm1
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jnz     .Lav_jsl
.Lav_jd:
        incq    %r10
        cmpq    %r13, %r10
        jb      .Lav_k

        /* --- tmp row *= alpha --- */
        movq    %r9, %rsi
        movq    %r12, %rax
.Lav_av:
        cmpq    $8, %rax
        jb      .Lav_aend
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm7, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rax
        jmp     .Lav_av
.Lav_aend:
        cmpq    $4, %rax
        jb      .Lav_as
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
.Lav_as:
        testq   %rax, %rax
        jz      .Lav_alldone
.Lav_asl:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lav_asl
.Lav_alldone:
        incq    %r8
        cmpq    %r15, %r8
        jb      .Lav_i

        /* ============ D = beta * D + tmp * C ============ */
        xorq    %r8, %r8                        /* i = 0 */
.Lav_i2:
        movq    -72(%rbp), %r9                  /* D base */
        movq    %r14, %rax
        imulq   %r8, %rax
        shlq    $3, %rax
        addq    %rax, %r9                       /* &D[i][0] */

        movq    -80(%rbp), %rbx                 /* tmp base */
        movq    %r12, %rcx
        imulq   %r8, %rcx
        shlq    $3, %rcx
        addq    %rcx, %rbx                      /* &tmp[i][0] */

        movq    -64(%rbp), %rdx                 /* C base */

        /* --- D row *= beta --- */
        movq    %r9, %rsi
        movq    %r14, %rax
.Lav_sv:
        cmpq    $8, %rax
        jb      .Lav_send
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm6, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        subq    $8, %rax
        jmp     .Lav_sv
.Lav_send:
        cmpq    $4, %rax
        jb      .Lav_ss
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm6, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
.Lav_ss:
        testq   %rax, %rax
        jz      .Lav_sd
.Lav_ssl:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm6, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lav_ssl
.Lav_sd:

        /* --- j loop: D[i,:] += tmp[i][j] * C[j,:] --- */
        xorq    %r10, %r10                      /* j = 0 */
.Lav_j2:
        vbroadcastsd (%rbx,%r10,8), %ymm0       /* tmp[i][j] */

        movq    %r14, %rax
        imulq   %r10, %rax                      /* j * nl */
        leaq    (%rdx,%rax,8), %rdi             /* &C[j][0] */

        movq    %r9, %rsi
        movq    %r14, %rax                      /* nl */
.Lav_lv:
        cmpq    $8, %rax
        jb      .Lav_lend
        vmovupd (%rsi), %ymm1
        vmovupd (%rdi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd 32(%rdi), %ymm4
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %rax
        jmp     .Lav_lv
.Lav_lend:
        cmpq    $4, %rax
        jb      .Lav_ls
        vmovupd (%rsi), %ymm1
        vmovupd (%rdi), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax
.Lav_ls:
        testq   %rax, %rax
        jz      .Lav_ld
.Lav_lsl:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%rsi), %xmm1
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rax
        jnz     .Lav_lsl
.Lav_ld:
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lav_j2
        incq    %r8
        cmpq    %r15, %r8
        jb      .Lav_i2

        vzeroupper
        jmp     .Ldone

/* =================================================================
 *   SSE2 (2 doubles wide) implementation  -- always safe fallback
 * =================================================================
 */
.Lsse:
        movsd   -88(%rbp), %xmm7
        unpcklpd %xmm7, %xmm7                   /* alpha,alpha */
        movsd   -96(%rbp), %xmm6
        unpcklpd %xmm6, %xmm6                   /* beta,beta   */

        /* ============ tmp = A * B ; tmp *= alpha ============ */
        xorq    %r8, %r8
.Lss_i:
        movq    -80(%rbp), %r9
        movq    %r12, %rax
        imulq   %r8, %rax
        shlq    $3, %rax
        addq    %rax, %r9                       /* &tmp[i][0] */

        movq    -48(%rbp), %rbx
        movq    %r13, %rcx
        imulq   %r8, %rcx
        shlq    $3, %rcx
        addq    %rcx, %rbx                      /* &A[i][0] */

        movq    -56(%rbp), %rdx                 /* B base */

        /* --- zero tmp row --- */
        xorpd   %xmm5, %xmm5
        movq    %r9, %rsi
        movq    %r12, %rax
.Lss_zv:
        cmpq    $4, %rax
        jb      .Lss_zt
        movupd  %xmm5, (%rsi)
        movupd  %xmm5, 16(%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        jmp     .Lss_zv
.Lss_zt:
        cmpq    $2, %rax
        jb      .Lss_zs
        movupd  %xmm5, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax
.Lss_zs:
        testq   %rax, %rax
        jz      .Lss_zd
        movsd   %xmm5, (%rsi)
.Lss_zd:

        /* --- k loop --- */
        xorq    %r10, %r10
.Lss_k:
        movsd   (%rbx,%r10,8), %xmm0
        mulsd   %xmm7, %xmm0                    /* alpha * A[i][k] */
        unpcklpd %xmm0, %xmm0

        movq    %r12, %rax
        imulq   %r10, %rax
        leaq    (%rdx,%rax,8), %rdi             /* &B[k][0] */

        movq    %r9, %rsi
        movq    %r12, %rax
.Lss_jv:
        cmpq    $4, %rax
        jb      .Lss_jend
        movupd  (%rsi), %xmm1
        movupd  (%rdi), %xmm2
        movupd  16(%rsi), %xmm3
        movupd  16(%rdi), %xmm4
        mulpd   %xmm0, %xmm2
        mulpd   %xmm0, %xmm4
        addpd   %xmm1, %xmm2
        addpd   %xmm3, %xmm4
        movupd  %xmm2, (%rsi)
        movupd  %xmm4, 16(%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lss_jv
.Lss_jend:
        cmpq    $2, %rax
        jb      .Lss_js
        movupd  (%rsi), %xmm1
        movupd  (%rdi), %xmm2
        mulpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rsi)
        addq    $16, %rsi
        addq    $16, %rdi
        subq    $2, %rax
.Lss_js:
        testq   %rax, %rax
        jz      .Lss_jd
        movsd   (%rdi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   (%rsi), %xmm1
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%rsi)
.Lss_jd:
        incq    %r10
        cmpq    %r13, %r10
        jb      .Lss_k

        /* --- tmp row *= alpha --- */
        movq    %r9, %rsi
        movq    %r12, %rax
.Lss_av:
        cmpq    $4, %rax
        jb      .Lss_aend
        movupd  (%rsi), %xmm1
        movupd  16(%rsi), %xmm2
        mulpd   %xmm7, %xmm1
        mulpd   %xmm7, %xmm2
        movupd  %xmm1, (%rsi)
        movupd  %xmm2, 16(%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        jmp     .Lss_av
.Lss_aend:
        cmpq    $2, %rax
        jb      .Lss_as
        movupd  (%rsi), %xmm1
        mulpd   %xmm7, %xmm1
        movupd  %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax
.Lss_as:
        testq   %rax, %rax
        jz      .Lss_alldone
        movsd   (%rsi), %xmm1
        mulsd   %xmm7, %xmm1
        movsd   %xmm1, (%rsi)
.Lss_alldone:
        incq    %r8
        cmpq    %r15, %r8
        jb      .Lss_i

        /* ============ D = beta * D + tmp * C ============ */
        xorq    %r8, %r8
.Lss_i2:
        movq    -72(%rbp), %r9
        movq    %r14, %rax
        imulq   %r8, %rax
        shlq    $3, %rax
        addq    %rax, %r9                       /* &D[i][0] */

        movq    -80(%rbp), %rbx
        movq    %r12, %rcx
        imulq   %r8, %rcx
        shlq    $3, %rcx
        addq    %rcx, %rbx                      /* &tmp[i][0] */

        movq    -64(%rbp), %rdx                 /* C base */

        /* --- D row *= beta --- */
        movq    %r9, %rsi
        movq    %r14, %rax
.Lss_sv:
        cmpq    $4, %rax
        jb      .Lss_send
        movupd  (%rsi), %xmm1
        movupd  16(%rsi), %xmm2
        mulpd   %xmm6, %xmm1
        mulpd   %xmm6, %xmm2
        movupd  %xmm1, (%rsi)
        movupd  %xmm2, 16(%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        jmp     .Lss_sv
.Lss_send:
        cmpq    $2, %rax
        jb      .Lss_ss
        movupd  (%rsi), %xmm1
        mulpd   %xmm6, %xmm1
        movupd  %xmm1, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax
.Lss_ss:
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
        unpcklpd %xmm0, %xmm0                   /* tmp[i][j] */

        movq    %r14, %rax
        imulq   %r10, %rax
        leaq    (%rdx,%rax,8), %rdi             /* &C[j][0] */

        movq    %r9, %rsi
        movq    %r14, %rax
.Lss_lv:
        cmpq    $4, %rax
        jb      .Lss_lend
        movupd  (%rsi), %xmm1
        movupd  (%rdi), %xmm2
        movupd  16(%rsi), %xmm3
        movupd  16(%rdi), %xmm4
        mulpd   %xmm0, %xmm2
        mulpd   %xmm0, %xmm4
        addpd   %xmm1, %xmm2
        addpd   %xmm3, %xmm4
        movupd  %xmm2, (%rsi)
        movupd  %xmm4, 16(%rsi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lss_lv
.Lss_lend:
        cmpq    $2, %rax
        jb      .Lss_ls
        movupd  (%rsi), %xmm1
        movupd  (%rdi), %xmm2
        mulpd   %xmm0, %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rsi)
        addq    $16, %rsi
        addq    $16, %rdi
        subq    $2, %rax
.Lss_ls:
        testq   %rax, %rax
        jz      .Lss_ld
        movsd   (%rdi), %xmm2
        mulsd   %xmm0, %xmm2
        movsd   (%rsi), %xmm1
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%rsi)
.Lss_ld:
        incq    %r10
        cmpq    %r12, %r10
        jb      .Lss_j2
        incq    %r8
        cmpq    %r15, %r8
        jb      .Lss_i2

/* =================================================================
 *   epilogue
 * ================================================================= */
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
