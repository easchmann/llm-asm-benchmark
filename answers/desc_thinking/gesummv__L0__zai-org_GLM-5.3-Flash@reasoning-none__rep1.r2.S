/* -------------------------------------------------------------------- */
/*  void gesummv(long n, double alpha, double beta,                     */
/*               const double *A, const double *B,                      */
/*               double *tmp, const double *x, double *y);              */
/*                                                                      */
/*  System V AMD64 (Linux), GNU assembler, AT&T syntax.                 */
/*  Register assignment (mixed INTEGER / SSE args):                     */
/*      n -> %rdi    alpha -> %xmm0    beta  -> %xmm1                   */
/*      A -> %rsi    B -> %rdx         tmp  -> %rcx                     */
/*      x -> %r8     y -> %r9                                           */
/*                                                                      */
/*  For each row i:                                                     */
/*      dotA = sum_j A[i*n+j]*x[j]   -> tmp[i]                          */
/*      dotB = sum_j B[i*n+j]*x[j]                                      */
/*      y[i] = alpha*dotA + beta*dotB                                   */
/*                                                                      */
/*  Plain SSE2 instructions only (portable to every x86-64 core).       */
/*  Works for any n >= 1, no calls, no assumptions about sizes.        */
/* -------------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              /* rbx = n                       */
        mov     %rsi, %r12              /* r12 = A matrix base           */
        mov     %rdx, %r13              /* r13 = B matrix base           */
        mov     %r8,  %r14              /* r14 = x vector base           */
        mov     %r9,  %r15              /* r15 = &y[i]                   */
        mov     %rcx, %rbp              /* rbp = &tmp[i]                 */
        xor     %r11d, %r11d            /* r11 = i = 0                   */

.Lrow:                                          /* ---- one row -------- */
        cmp     %rbx, %r11              /* all rows done?                */
        jge     .Ldone

        mov     %r11, %rax
        imul    %rbx, %rax              /* rax = i*n                     */
        lea     (%r12,%rax,8), %rsi     /* rsi = &A[i][0]                */
        lea     (%r13,%rax,8), %rdx     /* rdx = &B[i][0]                */
        mov     %r14, %rdi              /* rdi = &x[0]                   */

        xorpd   %xmm2, %xmm2            /* dotA accumulator (2 lanes)    */
        xorpd   %xmm3, %xmm3            /* dotB accumulator (2 lanes)    */
        mov     %rbx, %rcx              /* rcx = j counter = n           */

        .p2align 4
.Lvec2:                                         /* 2 doubles per pass    */
        cmp     $2, %rcx
        jb      .Lscalar
        movupd  (%rdi), %xmm4           /* x[j..j+1]                     */
        movupd  (%rsi), %xmm5           /* A[i][j..j+1]                  */
        mulpd   %xmm4, %xmm5            /* A*x                           */
        addpd   %xmm5, %xmm2
        movupd  (%rdx), %xmm5           /* B[i][j..j+1]                  */
        mulpd   %xmm4, %xmm5            /* B*x                           */
        addpd   %xmm5, %xmm3
        add     $16, %rdi
        add     $16, %rsi
        add     $16, %rdx
        sub     $2, %rcx
        jnz     .Lvec2

.Lscalar:                                       /* scalar remainder      */
        test    %rcx, %rcx
        jz      .Lreduce
.Lscalar1:
        movsd   (%rdi), %xmm4           /* x[j]                          */
        movsd   (%rsi), %xmm5           /* A[i][j]                       */
        mulsd   %xmm4, %xmm5            /* A[i][j]*x[j]                  */
        addsd   %xmm5, %xmm2
        movsd   (%rdx), %xmm5           /* B[i][j]                       */
        mulsd   %xmm4, %xmm5            /* B[i][j]*x[j]                  */
        addsd   %xmm5, %xmm3
        add     $8, %rdi
        add     $8, %rsi
        add     $8, %rdx
        sub     $1, %rcx
        jnz     .Lscalar1

.Lreduce:                                       /* horizontal sums       */
        movhlps %xmm2, %xmm4            /* xmm4 = high lane of accA      */
        addsd   %xmm4, %xmm2            /* xmm2 = dotA                   */
        movsd   %xmm2, (%rbp)           /* tmp[i] = dotA                 */

        movhlps %xmm3, %xmm5            /* xmm5 = high lane of accB      */
        addsd   %xmm5, %xmm3            /* xmm3 = dotB                   */

        /* y[i] = alpha*dotA + beta*dotB */
        mulsd   %xmm0, %xmm2            /* alpha * dotA                  */
        mulsd   %xmm1, %xmm3            /* beta  * dotB                  */
        addsd   %xmm3, %xmm2
        movsd   %xmm2, (%r15)           /* y[i]                          */

        add     $8, %rbp
        add     $8, %r15                /* advance y/tmp element walkers */
        inc     %r11
        jmp     .Lrow

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
