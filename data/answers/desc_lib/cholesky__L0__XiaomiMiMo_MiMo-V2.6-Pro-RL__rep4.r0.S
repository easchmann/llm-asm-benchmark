/*
 *  long cholesky(long n, double *A);
 *
 *  In-place Cholesky factorization of the n x n row-major matrix A.
 *  System V AMD64 ABI:  n in %rdi, A in %rsi, return value in %rax.
 *
 *  All arithmetic is performed strictly in the source order:
 *      d = A[j][j] - sum_{k<j} A[j][k]^2
 *      A[j][j] = sqrt(d)
 *      s = A[i][j] - sum_{k<j} A[i][k]*A[j][k]
 *      A[i][j] = s/d
 *  so the results are bit-identical to the reference C code.
 *
 *  Register allocation
 *      %r12  n
 *      %r13  j                       (row/column index)
 *      %rbx  &A[j*n]                 (current row of the pivot column)
 *      %r8   8*n                     (row stride in bytes)
 *      %r9   &A[0] + 8*n*n           (one past the last row)
 *      %rsi  &A[i*n]                 (current row in the update loop)
 *      %xmm0 accumulator, %xmm1/%xmm2 temps, %xmm3 d
 */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r12              /* %r12 = n                       */
        movq    %rdi, %r8
        salq    $3, %r8                 /* %r8  = 8*n  (row stride)       */
        movq    %rdi, %rax
        imulq   %rdi, %rax              /* %rax = n*n                     */
        leaq    (%rsi,%rax,8), %r9      /* %r9  = one past the last row   */
        movq    %rsi, %rbx              /* %rbx = &A[j*n], starts at j=0  */
        xorq    %r13, %r13              /* %r13 = j = 0                   */

        .p2align 4
.Lj_loop:
        cmpq    %r12, %r13
        jge     .Lret0                  /* j >= n -> return 0             */

        /* ---- d = A[j*n + j]; for k<j: d -= A[j*n+k]*A[j*n+k] ------- */
        movsd   (%rbx,%r13,8), %xmm0    /* d = A[j][j]                    */
        movq    %rbx, %rcx              /* k pointer = &A[j*n]            */
        movq    %r13, %rdx              /* remaining count = j            */
        testq   %rdx, %rdx
        jle     .Lk1_done
.Lk1:
        movsd   (%rcx), %xmm1           /* A[j*n+k]                       */
        mulsd   %xmm1, %xmm1            /* squared (exactly as in C)      */
        subsd   %xmm1, %xmm0            /* d -= ...                       */
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lk1
.Lk1_done:

        /* ---- if (!(d > 0.0)) return j+1; ---------------------------- */
        xorpd   %xmm1, %xmm1            /* +0.0                           */
        ucomisd %xmm1, %xmm0            /* compare d with 0.0             */
        jbe     .Lret_j1                /* d<=0 or NaN -> return j+1      */

        sqrtsd  %xmm0, %xmm0            /* d = sqrt(d)                    */
        movsd   %xmm0, (%rbx,%r13,8)    /* A[j*n+j] = d                   */
        movapd  %xmm0, %xmm3            /* keep d in %xmm3                */

        /* ---- for i = j+1 .. n-1 ------------------------------------- */
        leaq    (%rbx,%r8), %rsi        /* %rsi = &A[(j+1)*n]             */
.Li_loop:
        cmpq    %r9, %rsi
        jae     .Lj_next

        /* s = A[i*n+j]; for k<j: s -= A[i*n+k]*A[j*n+k]; A[i*n+j] = s/d */
        movsd   (%rsi,%r13,8), %xmm0    /* s = A[i][j]                    */
        movq    %r13, %r11              /* count = j                      */
        testq   %r11, %r11
        jle     .Lk2_done
        movq    %rsi, %rcx              /* pointer into row i             */
        movq    %rbx, %rdx              /* pointer into row j             */
.Lk2:
        movsd   (%rcx), %xmm1           /* A[i*n+k]                       */
        movsd   (%rdx), %xmm2           /* A[j*n+k]                       */
        mulsd   %xmm2, %xmm1            /* product (exactly as in C)      */
        subsd   %xmm1, %xmm0            /* s -= ...                       */
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %r11
        jnz     .Lk2
.Lk2_done:
        divsd   %xmm3, %xmm0            /* s / d                          */
        movsd   %xmm0, (%rsi,%r13,8)    /* A[i*n+j] = s/d                 */
        addq    %r8, %rsi               /* next row i                     */
        jmp     .Li_loop

.Lj_next:
        addq    %r8, %rbx               /* %rbx = &A[(j+1)*n]             */
        incq    %r13                    /* j++                            */
        jmp     .Lj_loop

.Lret0:
        xorl    %eax, %eax              /* return 0                       */
        jmp     .Ldone
.Lret_j1:
        leaq    1(%r13), %rax           /* return j+1                     */
.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
