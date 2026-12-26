/* gemver function in x86-64 assembly (AT&T syntax)
   void gemver(long n, double alpha, double beta, double *A,
               const double *u1, const double *v1, const double *u2,
               const double *v2, double *w, double *x,
               const double *y, const double *z)
*/

    .text
    .globl gemver
    .type gemver, @function
gemver:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp           /* local storage for w, x, y, z */

    /* Save integer/pointer arguments in callee-saved registers */
    movq    %rdi, %rbx          /* n */
    movq    %rsi, %r12          /* A */
    movq    %rdx, %r13          /* u1 */
    movq    %rcx, %r14          /* v1 */
    movq    %r8,  %r15          /* u2 */
    /* v2 remains in %r9 for now */

    /* Save alpha, beta in xmm6, xmm7 (caller-saved, but no calls) */
    movsd   %xmm0, %xmm6        /* alpha */
    movsd   %xmm1, %xmm7        /* beta */

    /* Load w, x, y, z pointers from the stack and store to local area */
    movq    16(%rbp), %rax
    movq    %rax, -72(%rbp)     /* w */
    movq    24(%rbp), %rax
    movq    %rax, -64(%rbp)     /* x */
    movq    32(%rbp), %rax
    movq    %rax, -56(%rbp)     /* y */
    movq    40(%rbp), %rax
    movq    %rax, -48(%rbp)     /* z */

    /* -------------------------------------------------------------
       Step 1: A += u1*v1^T + u2*v2^T
       For i in [0,n):
         rowbase = &A[i*n]
         u1i = u1[i], u2i = u2[i]
         For j in [0,n):
           A[i*n+j] += u1i*v1[j] + u2i*v2[j]
       ------------------------------------------------------------- */
    xorl    %edi, %edi          /* i = 0 */
.L_gemver_A_outer:
    /* compute rowbase = A + i*n*8 */
    movq    %rdi, %rax
    imulq   %rbx, %rax          /* i*n */
    shlq    $3, %rax            /* *8 */
    leaq    (%r12,%rax), %r8    /* rowbase */

    /* load u1[i], u2[i] */
    movsd   (%r13,%rdi,8), %xmm0
    movsd   (%r15,%rdi,8), %xmm1

    /* inner loop over j */
    xorl    %ecx, %ecx          /* j = 0 */
.L_gemver_A_inner:
    /* v1[j], v2[j] */
    movsd   (%r14,%rcx,8), %xmm2
    movsd   (%r9,%rcx,8), %xmm3

    /* u1[i]*v1[j] */
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4

    /* u2[i]*v2[j] */
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4        /* sum */

    /* A[i*n+j] += sum */
    movsd   (%r8,%rcx,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r8,%rcx,8)

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_gemver_A_inner

    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_gemver_A_outer

    /* -------------------------------------------------------------
       Step 2: x += beta * A^T * y + z
       For i in [0,n):
         sum = Σ_j A[j*n+i] * y[j]
         x[i] += beta*sum + z[i]
       ------------------------------------------------------------- */
    /* Load y, z, x pointers */
    movq    -56(%rbp), %r10     /* y */
    movq    -48(%rbp), %r11     /* z */
    movq    -64(%rbp), %r9      /* x */

    xorl    %edi, %edi          /* i = 0 */
.L_gemver_x_outer:
    pxor    %xmm8, %xmm8        /* sum = 0.0 */
    xorl    %ecx, %ecx          /* j = 0 */
.L_gemver_x_inner:
    /* offset = j*n + i */
    movq    %rcx, %rdx
    imulq   %rbx, %rdx
    addq    %rdi, %rdx

    /* A[j*n+i] * y[j] */
    movsd   (%r12,%rdx,8), %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm8

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_gemver_x_inner

    /* x[i] += beta*sum + z[i] */
    mulsd   %xmm7, %xmm8        /* beta*sum */
    movsd   (%r11,%rdi,8), %xmm0
    addsd   %xmm0, %xmm8        /* + z[i] */
    movsd   (%r9,%rdi,8), %xmm1
    addsd   %xmm8, %xmm1
    movsd   %xmm1, (%r9,%rdi,8)

    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_gemver_x_outer

    /* -------------------------------------------------------------
       Step 3: w += alpha * A * x   (x is updated)
       For i in [0,n):
         sum = Σ_j A[i*n+j] * x[j]
         w[i] += alpha*sum
       ------------------------------------------------------------- */
    movq    -72(%rbp), %r10     /* w */
    /* x pointer already in %r9 */

    xorl    %edi, %edi          /* i = 0 */
.L_gemver_w_outer:
    pxor    %xmm8, %xmm8        /* sum = 0.0 */
    /* rowbase = A + i*n*8 */
    movq    %rdi, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %r11   /* rowbase */

    xorl    %ecx, %ecx          /* j = 0 */
.L_gemver_w_inner:
    /* A[i*n+j] * x[j] */
    movsd   (%r11,%rcx,8), %xmm0
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm8

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .L_gemver_w_inner

    /* w[i] += alpha*sum */
    mulsd   %xmm6, %xmm8        /* alpha*sum */
    movsd   (%r10,%rdi,8), %xmm0
    addsd   %xmm8, %xmm0
    movsd   %xmm0, (%r10,%rdi,8)

    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .L_gemver_w_outer

    /* Epilogue */
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
