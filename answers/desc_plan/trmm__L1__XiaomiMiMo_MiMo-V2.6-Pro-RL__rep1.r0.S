/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A: m x m, row-major, unit lower triangular; only A[k][i] with k > i is used.
 * B: m x n, row-major, overwritten in place.
 *
 *   for i = 0 .. m-1
 *     for k = i+1 .. m-1
 *       B[i][j] += A[k][i] * B[k][j]      (all j)
 *     B[i][j] *= alpha                     (all j)
 *
 * Parameters (System V AMD64):
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Register map:
 *   rdi  = rows left (m - i)
 *   r12  = strideA = m*8          r13 = strideB = n*8
 *   r14  = &B[i][0]               r15 = end of row i (= &B[i][0] + r13)
 *   r8   = &A[i+1][i]             r9  = cursor down column i of A
 *   rbx  = &B[k][0] in the k loop r10 = cursor into row i
 *   r11  = cursor into row k      rax = k iteration count
 *   ymm15 = [alpha]*4, ymm0 = [A[k][i]]*4
 * No calls, no stack slots; rbx/r12..r15 are saved/restored.
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi              /* m >= 1 by contract; cheap guard */
        jle     .L_done

        leaq    (,%rdi,8), %r12         /* strideA = m * 8 bytes */
        leaq    (,%rsi,8), %r13         /* strideB = n * 8 bytes */
        vbroadcastsd %xmm0, %ymm15      /* ymm15 = [alpha,alpha,alpha,alpha] */

        movq    %rcx, %r14              /* pBi = &B[0][0] */
        leaq    (%rdx,%r12), %r8        /* r8  = &A[1][0] = &A[0+1][0] */
        /* rdi = m - i (rows left) */

        .p2align 4
.L_i_loop:
        leaq    (%r14,%r13), %r15       /* e = one past end of row i */
        leaq    -1(%rdi), %rax          /* k iterations = m - i - 1 */
        testq   %rax, %rax
        jle     .L_scale                /* last row: empty sum, only alpha */

        movq    %r8, %r9                /* r9  = &A[i+1][i] */
        leaq    (%r14,%r13), %rbx       /* rbx = &B[i+1][0] */

        .p2align 4
.L_k_loop:
        vbroadcastsd (%r9), %ymm0       /* w = A[k][i], all lanes */
        movq    %r14, %r10
        movq    %rbx, %r11

        movq    %r13, %rsi
        shrq    $5, %rsi                /* # of 4-double chunks = n/4 */
        jz      .L_acc_tail

        .p2align 4
.L_acc_vec:
        vmovupd (%r10), %ymm2           /* B[i][j..j+3] */
        vmovupd (%r11), %ymm1           /* B[k][j..j+3] */
        vmulpd  %ymm0, %ymm1, %ymm1     /* w * B[k][...] */
        vaddpd  %ymm1, %ymm2, %ymm2     /* B[i][...] + w*B[k][...] */
        vmovupd %ymm2, (%r10)
        addq    $32, %r10
        addq    $32, %r11
        decq    %rsi
        jnz     .L_acc_vec

.L_acc_tail:                            /* remainder 0, 8, 16 or 24 bytes */
        movq    %r15, %rsi
        subq    %r10, %rsi
        cmpq    $16, %rsi
        jb      .L_acc_1
        vmovupd (%r10), %xmm2           /* 2 doubles */
        vmovupd (%r11), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2
        vmovupd %xmm2, (%r10)
        addq    $16, %r10
        addq    $16, %r11
.L_acc_1:
        cmpq    %r15, %r10
        je      .L_acc_done
        vmovsd  (%r10), %xmm2           /* 1 double */
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
.L_acc_done:
        addq    %r12, %r9               /* next row of A, same column i */
        addq    %r13, %rbx              /* next row of B */
        decq    %rax
        jnz     .L_k_loop

.L_scale:
        movq    %r14, %r10
        movq    %r13, %rsi
        shrq    $5, %rsi
        jz      .L_scale_tail

        .p2align 4
.L_scale_vec:
        vmovupd (%r10), %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd %ymm2, (%r10)
        addq    $32, %r10
        decq    %rsi
        jnz     .L_scale_vec

.L_scale_tail:
        movq    %r15, %rsi
        subq    %r10, %rsi
        cmpq    $16, %rsi
        jb      .L_scale_1
        vmovupd (%r10), %xmm2
        vmulpd  %xmm15, %xmm2, %xmm2
        vmovupd %xmm2, (%r10)
        addq    $16, %r10
.L_scale_1:
        cmpq    %r15, %r10
        je      .L_scale_done
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
.L_scale_done:
        addq    %r13, %r14              /* next row of B */
        addq    %r12, %r8
        addq    $8, %r8                 /* next column of A: &A[i+2][i+1] */
        decq    %rdi
        jnz     .L_i_loop

.L_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
