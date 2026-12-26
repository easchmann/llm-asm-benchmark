/*
 * long cholesky(long n, double *A)
 *
 * In-place Cholesky factorisation of an n x n symmetric positive definite
 * matrix stored row-major (element (i,j) is A[i*n + j]).
 *
 *   for j = 0 .. n-1:
 *       d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
 *       if !(d > 0) return j+1
 *       A[j][j] = sqrt(d)
 *       for i = j+1 .. n-1:
 *           A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k]*A[j][k]) / A[j][j]
 *   return 0
 *
 * x86-64, System V AMD64 ABI (n in %rdi, A in %rsi, result in %rax),
 * GNU assembler, AT&T syntax, SSE2 only (runs on every x86-64 CPU).
 * Leaf function: it calls nothing and uses no stack space other than the
 * four callee-saved registers saved in the prologue.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function

cholesky:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        xorq    %rax, %rax              /* default result: 0            */
        testq   %rdi, %rdi
        jle     .Lret                   /* n <= 0: nothing to do        */

        movq    %rdi, %rbx              /* rbx = n                      */
        leaq    (,%rdi,8), %r14         /* r14 = 8*n  = row stride      */
        movq    %rsi, %r13              /* r13 = &A[j][0], row j        */
        xorpd   %xmm6, %xmm6            /* xmm6 = 0.0                   */
        xorq    %r12, %r12              /* j = 0                        */

/* ------------------------------------------------------------------ *
 *  column loop:  r12 = j ,  r13 = &A[j][0] ,  xmm5 = A[j][j] (=sqrt)  *
 * ------------------------------------------------------------------ */
        .p2align 4
.Lcol:
        cmpq    %rbx, %r12
        jge     .Lok                    /* all columns done -> return 0 */

        /* ---- s = sum_{k<j} A[j][k]^2 -------------------------------- */

        xorpd   %xmm0, %xmm0            /* accumulator 0 (2 lanes)      */
        xorpd   %xmm1, %xmm1            /* accumulator 1 (2 lanes)      */
        movq    %r13, %rdi              /* rdi = &A[j][0]               */
        movq    %r12, %rax
        shrq    $2, %rax                /* j/4 groups of 4 elements     */
        jz      .Ld_tail

        .p2align 4
.Ld4:
        movupd  (%rdi), %xmm2           /* A[j][k],   A[j][k+1]         */
        movupd  16(%rdi), %xmm3         /* A[j][k+2], A[j][k+3]         */
        mulpd   %xmm2, %xmm2            /* square                       */
        mulpd   %xmm3, %xmm3
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm1
        addq    $32, %rdi
        decq    %rax
        jnz     .Ld4

.Ld_tail:
        movq    %r12, %rax              /* remainder = j mod 4          */
        andq    $3, %rax
        cmpq    $2, %rax
        jl      .Ld_one
        movupd  (%rdi), %xmm2           /* two leftover elements        */
        mulpd   %xmm2, %xmm2
        addpd   %xmm2, %xmm0
        addq    $16, %rdi
        subq    $2, %rax
.Ld_one:
        testq   %rax, %rax
        jz      .Ld_red
        movsd   (%rdi), %xmm2           /* one leftover element         */
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm0

.Ld_red:                                /* s = (a0+a1) + (b0+b1)        */
        addsd   %xmm1, %xmm0            /* xmm0.lo = a0+b0  (hi = a1)   */
        movapd  %xmm0, %xmm2
        unpckhpd %xmm2, %xmm2           /* xmm2.lo = a1                 */
        addsd   %xmm2, %xmm0            /* a0+b0+a1                     */
        unpckhpd %xmm1, %xmm1           /* xmm1.lo = b1                 */
        addsd   %xmm1, %xmm0            /* xmm0.lo = s                  */

        /* ---- d = A[j][j] - s --------------------------------------- */

        movsd   (%r13,%r12,8), %xmm4
        subsd   %xmm0, %xmm4            /* d                            */

        /* ---- if !(d > 0.0) return j+1  (covers d<=0 and NaN) -------- */

        ucomisd %xmm6, %xmm4            /* flags for d ? 0.0            */
        jp      .Lfail                  /* unordered (NaN)              */
        jbe     .Lfail                  /* d <= 0 (also NaN)            */

        sqrtsd  %xmm4, %xmm5            /* xmm5 = A[j][j] = sqrt(d)     */
        movsd   %xmm5, (%r13,%r12,8)

        /* ---- rows i = j+1 .. n-1 ----------------------------------- */

        leaq    1(%r12), %r11           /* i = j+1                      */
        leaq    (%r13,%r14), %rax       /* &A[j+1][0]                   */

        .p2align 4
.Lrow:
        cmpq    %rbx, %r11
        jge     .Lrowdone

        /* s = sum_{k<j} A[i][k]*A[j][k]                               */

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        movq    %rax, %rdi              /* rdi = &A[i][0]  (advancing)  */
        movq    %r13, %rcx              /* rcx = &A[j][0]  (advancing)  */
        movq    %r12, %rdx
        shrq    $2, %rdx
        jz      .Lr_tail

        .p2align 4
.Lr4:
        movupd  (%rdi), %xmm2
        movupd  (%rcx), %xmm3
        mulpd   %xmm3, %xmm2            /* A[i][k..k+1]*A[j][k..k+1]    */
        addpd   %xmm2, %xmm0
        movupd  16(%rdi), %xmm2
        movupd  16(%rcx), %xmm3
        mulpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm1
        addq    $32, %rdi
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lr4

.Lr_tail:
        movq    %r12, %rdx
        andq    $3, %rdx
        cmpq    $2, %rdx
        jl      .Lr_one
        movupd  (%rdi), %xmm2
        movupd  (%rcx), %xmm3
        mulpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        addq    $16, %rdi
        addq    $16, %rcx
        subq    $2, %rdx
.Lr_one:
        testq   %rdx, %rdx
        jz      .Lr_red
        movsd   (%rdi), %xmm2
        movsd   (%rcx), %xmm3
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0

.Lr_red:                                /* s = (a0+a1) + (b0+b1)        */
        addsd   %xmm1, %xmm0            /* xmm0.lo = a0+b0  (hi = a1)   */
        movapd  %xmm0, %xmm2
        unpckhpd %xmm2, %xmm2           /* xmm2.lo = a1                 */
        addsd   %xmm2, %xmm0            /* a0+b0+a1                     */
        unpckhpd %xmm1, %xmm1           /* xmm1.lo = b1                 */
        addsd   %xmm1, %xmm0            /* xmm0.lo = s                  */

        /* A[i][j] = (A[i][j] - s) / A[j][j]                            */

        leaq    (%rax,%r12,8), %rdi     /* rdi = &A[i][j]               */
        movsd   (%rdi), %xmm4
        subsd   %xmm0, %xmm4
        divsd   %xmm5, %xmm4
        movsd   %xmm4, (%rdi)

        addq    %r14, %rax              /* next row: &A[i+1][0]         */
        incq    %r11
        jmp     .Lrow

.Lrowdone:
        addq    %r14, %r13              /* row j -> row j+1             */
        incq    %r12
        jmp     .Lcol

/* ------------------------------------------------------------------ */

.Lok:
        xorq    %rax, %rax              /* success: return 0            */
        jmp     .Lret

.Lfail:
        leaq    1(%r12), %rax           /* failure at column j: j+1     */

.Lret:
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
