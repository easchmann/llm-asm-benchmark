/*
 * syrk: lower-triangular symmetric rank-k update
 *   C <- beta*C + alpha*A*A^T   (only lower triangle j<=i is updated)
 * C is n x n, A is n x m, row-major, double precision.
 * n,m >= 1.  C and A do not alias.
 *
 * System V AMD64 ABI:  RDI=n, RSI=m, XMM0=alpha, XMM1=beta,
 *                      RDX=C, RCX=A
 */
.text
.align 32
.global syrk
.type   syrk,@function
syrk:
        /* ------------------------------------------------------------
         * prologue / argument save
         * ----------------------------------------------------------*/
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ------------------------------------------------------------
         * register mapping
         *   rdi = n           (rows of C and A)
         *   rsi = m           (cols of A)
         *   xmm0 = alpha
         *   xmm1 = beta
         *   rdx  = C          (n x n, row-major)
         *   rcx  = A          (n x m, row-major)
         *
         * callee-saved we will use:
         *   rbx = n
         *   r12 = m
         *   r13 = C
         *   r14 = A
         *   r15 = ldaC = n*8  (row stride of C in bytes)
         * ----------------------------------------------------------*/
        movq    %rdi, %rbx            /* n */
        movq    %rsi, %r12            /* m */
        movq    %rdx, %r13            /* C */
        movq    %rcx, %r14            /* A */

        /* ldaC = n * 8 */
        leaq    (%rbx,%rbx,4), %r15   /* 5*n */
        leaq    (%r15,%rbx,2), %r15   /* 5*n + 2*n = 7*n */
        salq    $3, %r15              /* *8 = n*8  (since 7*8=56, but we want n*8) */
        /* Simpler: ldaC = n * 8 */
        movq    %rbx, %r15
        salq    $3, %r15              /* r15 = n*8 */

        /* broadcast alpha, beta to YMM */
        vbroadcastsd    %xmm0, %ymm2          /* ymm2 = alpha */
        vbroadcastsd    %xmm1, %ymm3          /* ymm3 = beta  */

        /* ------------------------------------------------------------
         * outer loop over i = 0 .. n-1
         * ----------------------------------------------------------*/
        xorq    %rax, %rax            /* i = 0 */
.L_outer_i:
        cmpq    %rbx, %rax
        jge     .L_done_outer

        /* address of C[i][0] */
        leaq    (%r13,%rax,8), %rdi           /* rdi = &C[i][0] */

        /* scale existing lower triangle C[i][0..i] by beta */
        movq    %rax, %rcx                    /* j = 0 */
        /* scalar loop for beta scaling (j <= i, not vectorized for simplicity) */
.L_beta_scale:
        cmpq    %rax, %rcx
        jg      .L_beta_done
        vmovsd  (%rdi,%rcx,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi,%rcx,8)
        incq    %rcx
        jmp     .L_beta_scale
.L_beta_done:

        /* --------------------------------------------------------
         * inner product accumulation over k = 0 .. m-1
         * vectorized by 4 (AVX2, 256-bit = 4 doubles)
         * ------------------------------------------------------*/
        xorq    %rsi, %rsi            /* k = 0 */
        /* pointers to A[i][k] and A[j][k] will be computed inside j-loop */
        /* We will loop j = 0 .. i, and for each j, loop k vectorized */

        movq    %rax, %r8             /* r8 = i (saved) */

        /* For each j from 0 to i */
        xorq    %rcx, %rcx            /* j = 0 */
.L_loop_j:
        cmpq    %r8, %rcx
        jg      .L_done_j

        /* address of C[i][j] */
        leaq    (%rdi,%rcx,8), %r9    /* r9 = &C[i][j] */

        /* pointers to A[i][0] and A[j][0] */
        leaq    (%r14,%r8,8), %r10    /* r10 = A + i*m*8  (wrong stride) */
        /* Correct: A is n x m, row-major => row i starts at A + i*m*8 */
        /* r14 = A base, row stride = m*8 */
        /* Compute row stride once */
        /* We'll compute row_i = A + i*m*8, row_j = A + j*m*8 */
        /* Let's compute m8 = m*8 in a register */
        /* Use r11 for m*8 */
        /* Actually, compute outside loops */
        /* For now, compute inside (suboptimal but correct) */
        movq    %r12, %r11            /* m */
        salq    $3, %r11              /* m*8 */

        /* row_i = A + i*m8 */
        movq    %r8, %rdx
        imulq   %r11, %rdx            /* rdx = i*m*8 */
        leaq    (%r14,%rdx), %r10     /* r10 = &A[i][0] */

        /* row_j = A + j*m8 */
        movq    %rcx, %rdx
        imulq   %r11, %rdx            /* rdx = j*m*8 */
        leaq    (%r14,%rdx), %r11     /* r11 = &A[j][0] (reuse r11) */

        /* vectorized dot product: sum_{k} A[i][k]*A[j][k] */
        vxorpd  %ymm4, %ymm4, %ymm4   /* accumulator = 0 */
        xorq    %rdx, %rdx            /* k = 0 */
.L_loop_k_vec:
        cmpq    %r12, %rdx
        jge     .L_loop_k_rem

        /* load 4 doubles from A[i][k] and A[j][k] */
        vmovupd (%r10,%rdx,8), %ymm5
        vmovupd (%r11,%rdx,8), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $4, %rdx
        jmp     .L_loop_k_vec
.L_loop_k_rem:
        /* remainder loop for k */
        cmpq    %r12, %rdx
        jge     .L_dot_done
.L_rem_k:
        vmovsd  (%r10,%rdx,8), %xmm5
        vmovsd  (%r11,%rdx,8), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4   /* add low element only */
        incq    %rdx
        cmpq    %r12, %rdx
        jl      .L_rem_k

.L_dot_done:
        /* horizontal sum of ymm4 */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4
        /* now xmm4[0] = sum */

        /* multiply by alpha */
        vmulsd  %xmm2, %xmm4, %xmm4

        /* load C[i][j], add, store */
        vmovsd  (%r9), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r9)

        incq    %rcx                  /* j++ */
        jmp     .L_loop_j
.L_done_j:

        incq    %rax                  /* i++ */
        jmp     .L_outer_i
.L_done_outer:

        /* ------------------------------------------------------------
         * epilogue
         * ----------------------------------------------------------*/
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
.size syrk, .-syrk
