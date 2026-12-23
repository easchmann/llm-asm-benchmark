/*  void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *  Result:  for each i < m:
 *             for each j < n:
 *               for k = i+1 .. m-1:  B[i][j] += A[k][i] * B[k][j]
 *               B[i][j] *= alpha
 *
 *  Layout:  A (m x m, row-major), B (m x n, row-major).
 *  Registers:
 *      rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
 *      r15 = 8*n, r13 = 8*m, r12 = n & ~3 (vector j limit)
 *      r9  = i,   r8 = &B[i][0],  r10 = &B[k][0]
 *      rax = &A[k][i] (steps by 8*m), r11 = end pointer &A[m][i]
 *      rbx = j, ymm0 = alpha, ymm2 = A[k][i]
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        imulq   $8, %rsi, %r15            /* r15 = 8*n  (B row stride) */
        imulq   $8, %rdi, %r13            /* r13 = 8*m  (A row stride) */
        movq    %rsi, %r12
        andq    $-4, %r12                 /* r12 = n & ~3 */

        vbroadcastsd %xmm0, %ymm0         /* ymm0 = alpha */

        movq    %r13, %r14
        imulq   %rdi, %r14                /* r14 = 8*m*m */
        addq    %rdx, %r14                /* r14 = A + 8*m*m */

        xorq    %r9, %r9                  /* i = 0 */
        movq    %rcx, %r8                 /* r8 = &B[0][0] */

        .p2align 4
.L_row:
        /* rax = &A[i+1][i] = A + 8*((i+1)*m + i) */
        movq    %r9, %r11
        incq    %r11                      /* i + 1 */
        imulq   %rdi, %r11                /* (i+1)*m */
        addq    %r9, %r11                 /* (i+1)*m + i */
        leaq    (%rdx,%r11,8), %rax
        /* end of the k loop: &A[m][i] = A + 8*m*m + 8*i */
        leaq    (%r14,%r9,8), %r11
        /* row k = i+1 of B */
        leaq    (%r8,%r15), %r10

        .p2align 4
.L_k:
        cmpq    %r11, %rax
        jae     .L_kend                    /* k == m: row update done */

        vbroadcastsd (%rax), %ymm2         /* ymm2 = A[k][i] */

        xorq    %rbx, %rbx                 /* j = 0 */
        cmpq    %r12, %rbx
        jae     .L_ktail
        .p2align 4
.L_kvec:
        vmovupd (%r8,%rbx,8), %ymm3        /* B[i][j..j+3] */
        vmovupd (%r10,%rbx,8), %ymm4       /* B[k][j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .L_kvec
.L_ktail:
        cmpq    %rsi, %rbx
        jae     .L_knext
.L_kscal:
        vmovsd  (%r8,%rbx,8), %xmm3
        vmovsd  (%r10,%rbx,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jb      .L_kscal
.L_knext:
        addq    %r13, %rax                 /* next k: &A[k+1][i] */
        addq    %r15, %r10                 /* next row of B */
        jmp     .L_k

.L_kend:
        /* B[i][j] = alpha * B[i][j] */
        xorq    %rbx, %rbx
        cmpq    %r12, %rbx
        jae     .L_scale_tail
        .p2align 4
.L_scale_vec:
        vmovupd (%r8,%rbx,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rbx,8)
        addq    $4, %rbx
        cmpq    %r12, %rbx
        jb      .L_scale_vec
.L_scale_tail:
        cmpq    %rsi, %rbx
        jae     .L_rownext
.L_scale_scal:
        vmovsd  (%r8,%rbx,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rbx,8)
        incq    %rbx
        cmpq    %rsi, %rbx
        jb      .L_scale_scal

.L_rownext:
        addq    %r15, %r8                  /* next row of B */
        incq    %r9
        cmpq    %rdi, %r9
        jb      .L_row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
