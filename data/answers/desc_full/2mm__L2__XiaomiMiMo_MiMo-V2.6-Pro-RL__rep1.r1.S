/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   D = alpha * A * B * C + beta * D
 *
 * Row-major storage:
 *   A   : ni x nk,  (i,k) at A[i*nk + k]
 *   B   : nk x nj,  (k,j) at B[k*nj + j]
 *   C   : nj x nl,  (j,l) at C[j*nl + l]
 *   D   : ni x nl,  (i,l) at D[i*nl + l]      (input + output)
 *   tmp : ni x nj,  scratch (final contents unchecked)
 *
 * System V AMD64 ABI at entry:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8  = tmp, r9 = A
 *   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
 *
 * Algorithm:
 *   1) tmp := 0
 *   2) tmp[i][j] += (alpha*A[i][k]) * B[k][j]     k = 0 .. nk-1
 *   3) D := beta * D
 *   4) D[i][l]  += tmp[i][j] * C[j][l]            j = 0 .. nj-1
 *
 * Plain (unblocked) loop nest, all inner loops run over unit stride data.
 * Saved registers: rbx, r12-r15.  Locals (rbp relative):
 *   -48 alpha, -56 beta, -64 A, -72 B, -80 C, -88 D
 * Only tmp and D are stored to.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ---------------- prologue ---------------- */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp               /* locals live in rbp-48 .. rbp-88 */

        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        vmovsd  %xmm0, -48(%rbp)        /* alpha */
        vmovsd  %xmm1, -56(%rbp)        /* beta  */
        movq    %r8, %rbx               /* tmp base */
        movq    %r9, -64(%rbp)          /* A */
        movq    16(%rbp), %rax
        movq    %rax, -72(%rbp)         /* B */
        movq    24(%rbp), %rax
        movq    %rax, -80(%rbp)         /* C */
        movq    32(%rbp), %rax
        movq    %rax, -88(%rbp)         /* D */

        /* ============================================================
           1) tmp = 0            (ni*nj doubles, flat store)
           ============================================================ */
        movq    %r12, %rax
        imulq   %r13, %rax              /* ni*nj elements */
        movq    %rbx, %rdi
        vpxor   %ymm0, %ymm0, %ymm0
        cmpq    $16, %rax
        jb      .Lz_small
.Lz_big:
        vmovupd %ymm0,     (%rdi)
        vmovupd %ymm0,  32(%rdi)
        vmovupd %ymm0,  64(%rdi)
        vmovupd %ymm0,  96(%rdi)
        addq    $128, %rdi
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lz_big
.Lz_small:
        cmpq    $4, %rax
        jb      .Lz_tail
.Lz_vec:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lz_vec
.Lz_tail:
        testq   %rax, %rax
        je      .Lz_done
.Lz_sc:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .Lz_sc
.Lz_done:

        /* ============================================================
           2) tmp := alpha * (A*B)
              for i, for k:  tmp[i][j] += (alpha*A[i][k]) * B[k][j]
           ============================================================ */
        vmovsd  -48(%rbp), %xmm11       /* alpha */
        movq    %rbx, %rsi              /* tmp row cursor   */
        movq    -64(%rbp), %rdi         /* A element cursor */
        movq    %r12, %r8               /* i counter = ni   */
.L1_i:
        movq    -72(%rbp), %rdx         /* B row cursor = B base (every i) */
        movq    %r14, %rcx              /* k counter = nk */
.L1_k:
        vmovsd  (%rdi), %xmm0           /* a = A[i][k]      */
        vmulsd  %xmm11, %xmm0, %xmm0    /* a *= alpha       */
        vbroadcastsd %xmm0, %ymm0       /* ymm0 = [a,a,a,a] */

        movq    %rsi, %r9               /* tmp row cursor */
        movq    %rdx, %r10              /* B row cursor   */
        movq    %r13, %r11              /* j counter = nj */

        cmpq    $16, %r11
        jb      .L1_v1
.L1_v16:
        vmovupd      (%r10),   %ymm2
        vmovupd   32(%r10),   %ymm3
        vmovupd   64(%r10),   %ymm4
        vmovupd   96(%r10),   %ymm5
        vmulpd      %ymm0, %ymm2, %ymm2
        vmulpd      %ymm0, %ymm3, %ymm3
        vmulpd      %ymm0, %ymm4, %ymm4
        vmulpd      %ymm0, %ymm5, %ymm5
        vaddpd      (%r9),   %ymm2, %ymm2
        vaddpd   32(%r9),   %ymm3, %ymm3
        vaddpd   64(%r9),   %ymm4, %ymm4
        vaddpd   96(%r9),   %ymm5, %ymm5
        vmovupd      %ymm2,     (%r9)
        vmovupd      %ymm3,  32(%r9)
        vmovupd      %ymm4,  64(%r9)
        vmovupd      %ymm5,  96(%r9)
        addq    $128, %r10
        addq    $128, %r9
        subq    $16, %r11
        cmpq    $16, %r11
        jae     .L1_v16
.L1_v1:
        cmpq    $4, %r11
        jb      .L1_tail
.L1_v4:
        vmovupd      (%r10), %ymm2
        vmulpd       %ymm0, %ymm2, %ymm2
        vaddpd       (%r9),  %ymm2, %ymm2
        vmovupd      %ymm2,  (%r9)
        addq    $32, %r10
        addq    $32, %r9
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .L1_v4
.L1_tail:
        testq   %r11, %r11
        je      .L1_kdone
.L1_sc:
        vmovsd       (%r10), %xmm2
        vmulsd        %xmm0, %xmm2, %xmm2
        vaddsd        (%r9), %xmm2, %xmm2
        vmovsd        %xmm2, (%r9)
        addq    $8, %r10
        addq    $8, %r9
        decq    %r11
        jne     .L1_sc
.L1_kdone:
        addq    $8, %rdi                /* next A[i][k]  */
        leaq    (%rdx,%r13,8), %rdx     /* next B row    */
        decq    %rcx
        jne     .L1_k
        leaq    (%rsi,%r13,8), %rsi     /* next tmp row  */
        decq    %r8
        jne     .L1_i

        /* ============================================================
           3) D := beta * D       (ni*nl doubles, flat)
           ============================================================ */
        movq    -88(%rbp), %rdi         /* D */
        movq    %r12, %rax
        imulq   %r15, %rax              /* ni*nl elements */
        vmovsd  -56(%rbp), %xmm8        /* beta */
        vbroadcastsd %xmm8, %ymm8
        cmpq    $4, %rax
        jb      .Ld_tail
.Ld_vec:
        vmovupd      (%rdi), %ymm2
        vmulpd       %ymm8, %ymm2, %ymm2
        vmovupd      %ymm2,  (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Ld_vec
.Ld_tail:
        testq   %rax, %rax
        je      .Ld_done
.Ld_sc:
        vmovsd      (%rdi), %xmm2
        vmulsd       %xmm8, %xmm2, %xmm2
        vmovsd       %xmm2, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .Ld_sc
.Ld_done:

        /* ============================================================
           4) D := D + tmp*C
              for i, for j:  D[i][l] += tmp[i][j] * C[j][l]
           ============================================================ */
        movq    %rbx, %r8               /* tmp element cursor */
        movq    %r12, %r9               /* i counter = ni */
        movq    -88(%rbp), %rdx         /* D row pointer (advances per i) */
.L3_i:
        movq    -80(%rbp), %rax         /* C row cursor = C base (every i) */
        movq    %r13, %rcx              /* j counter = nj */
.L3_j:
        vmovsd  (%r8), %xmm0            /* t = tmp[i][j] */
        vbroadcastsd %xmm0, %ymm0       /* ymm0 = [t,t,t,t] */

        movq    %rdx, %rsi              /* D row cursor */
        movq    %rax, %rdi              /* C row cursor */
        movq    %r15, %r10              /* l counter = nl */

        cmpq    $16, %r10
        jb      .L3_v1
.L3_v16:
        vmovupd      (%rdi),   %ymm2
        vmovupd   32(%rdi),   %ymm3
        vmovupd   64(%rdi),   %ymm4
        vmovupd   96(%rdi),   %ymm5
        vmulpd      %ymm0, %ymm2, %ymm2
        vmulpd      %ymm0, %ymm3, %ymm3
        vmulpd      %ymm0, %ymm4, %ymm4
        vmulpd      %ymm0, %ymm5, %ymm5
        vaddpd      (%rsi),   %ymm2, %ymm2
        vaddpd   32(%rsi),   %ymm3, %ymm3
        vaddpd   64(%rsi),   %ymm4, %ymm4
        vaddpd   96(%rsi),   %ymm5, %ymm5
        vmovupd      %ymm2,     (%rsi)
        vmovupd      %ymm3,  32(%rsi)
        vmovupd      %ymm4,  64(%rsi)
        vmovupd      %ymm5,  96(%rsi)
        addq    $128, %rdi
        addq    $128, %rsi
        subq    $16, %r10
        cmpq    $16, %r10
        jae     .L3_v16
.L3_v1:
        cmpq    $4, %r10
        jb      .L3_tail
.L3_v4:
        vmovupd      (%rdi), %ymm2
        vmulpd       %ymm0, %ymm2, %ymm2
        vaddpd       (%rsi), %ymm2, %ymm2
        vmovupd      %ymm2,  (%rsi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .L3_v4
.L3_tail:
        testq   %r10, %r10
        je      .L3_ldone
.L3_sc:
        vmovsd       (%rdi), %xmm2
        vmulsd        %xmm0, %xmm2, %xmm2
        vaddsd       (%rsi), %xmm2, %xmm2
        vmovsd        %xmm2, (%rsi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r10
        jne     .L3_sc
.L3_ldone:
        addq    $8, %r8                 /* next tmp[i][j] */
        leaq    (%rax,%r15,8), %rax     /* next C row     */
        decq    %rcx
        jne     .L3_j
        leaq    (%rdx,%r15,8), %rdx     /* next D row     */
        decq    %r9
        jne     .L3_i

        /* ---------------- epilogue ---------------- */
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
