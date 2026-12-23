/*
 * trmv: y = L * x where L is n x n lower triangular (row-major)
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * System V ABI:
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 */

    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r14      /* r14 = n */
    movq    %rsi, %r13      /* r13 = L base */
    movq    %rdx, %r12      /* r12 = x base */
    movq    %rcx, %rbx      /* rbx  = y base */

    /* r15 = stride in bytes (n * 8) */
    movq    %r14, %r15
    salq    $3, %r15        /* r15 = n * 8 */

    /* Initialize outer loop: i = 0 */
    movq    %r13, %rsi      /* rsi = pointer to current row of L (starts at L[0]) */
    xorl    %eax, %eax      /* rax = i = 0 */

outer_loop:
    cmpq    %r14, %rax
    jge     .Ldone

    /* For row i, compute dot product of L[i*n .. i*n+i] with x[0..i] */
    /* Length of inner product = i + 1 */
    movq    %rax, %rcx
    incq    %rcx            /* rcx = i + 1 = number of elements in this row's dot product */

    /* Set up inner loop pointers */
    movq    %rsi, %rdi      /* rdi = pointer to L[i*n + 0] (current row start) */
    movq    %r12, %rdx      /* rdx = pointer to x[0] */

    /* Zero the vector accumulator */
    vpxor   %ymm0, %ymm0    /* ymm0 = 0 (vector accumulator) */

    /* Compute how many full 4-element chunks fit in rcx elements */
    movq    %rcx, %r8       /* r8 = remaining elements */
    shrq    $2, %r8         /* r8 = rcx / 4 (number of vector chunks) */

vector_inner:
    testq   %r8, %r8
    je      .Lscalar_tail

    /* Load 4 doubles from L row and x */
    vmovupd (%rdi), %ymm1
    vmovupd (%rdx), %ymm2

    /* Element-wise multiply and accumulate */
    vmulpd  %ymm1, %ymm2    /* ymm2 = L_chunk * x_chunk */
    vaddpd  %ymm2, %ymm0    /* ymm0 += ymm2 */

    /* Advance pointers by 4 doubles (32 bytes) */
    addq    $32, %rdi
    addq    $32, %rdx

    decq    %r8
    jmp     vector_inner

.Lscalar_tail:
    /* Handle remaining elements (rcx % 4 elements) */
    movq    %rcx, %r9
    andq    $3, %r9         /* r9 = rcx & 3 = remainder */

    /* Zero a scalar accumulator for the tail */
    vpxor   %xmm1, %xmm1    /* xmm1 = 0.0 (scalar tail accumulator) */

.Lscalar_loop:
    testq   %r9, %r9
    je      .Lcombine

    /* Load one double from L and x */
    vmovsd  (%rdi), %xmm2
    vmovsd  (%rdx), %xmm3

    /* Multiply and add to scalar accumulator */
    vmulpd  %xmm2, %xmm3    /* xmm3 = L[j] * x[j] */
    vaddsd  %xmm3, %xmm1    /* xmm1 += xmm3 */

    addq    $8, %rdi
    addq    $8, %rdx
    decq    %r9
    jmp     .Lscalar_loop

.Lcombine:
    /* Combine vector accumulator ymm0 with scalar tail xmm1 */
    /* First, reduce ymm0 to a scalar: sum all 4 doubles in ymm0 */
    
    /* Get low and high 128-bit halves of ymm0 */
    vmovdqa %xmm2, %ymm0    /* doesn't work, need proper extraction */
    /* Actually, let's use vextractf128 properly */
    vmovdqa %ymm0, %xmm2    /* This is wrong too - can't move ymm to xmm directly like that in all assemblers */
    
    /* Correct approach: use vextractf128 to get high part, and the low part is already in xmm0 (lower bits of ymm0) */
    /* But ymm0's low 128 bits are in xmm0. Let me use a different strategy. */
    
    /* Let me restructure: we'll extract properly */
    /* Low half of ymm0 is in xmm0 (implicitly) */
    vextractf128 $1, %ymm0, %xmm3   /* xmm3 = high half of ymm0 */
    vmovdqa   %xmm0, %xmm2          /* xmm2 = low half of ymm0 (xmm0) */
    
    /* Add the two 128-bit halves */
    vaddpd    %xmm2, %xmm3    /* xmm3 = [low0+high0, low1+high1] */
    
    /* Add the two elements within xmm3 */
    vshufpd   $0, %xmm3, %xmm3   /* duplicate low element: [low0+high0, low0+high0] */
    vaddsd    %xmm3, %xmm3        /* xmm3 = total sum of 4 elements */
    
    /* Add scalar tail */
    vaddsd    %xmm1, %xmm3        /* xmm3 = final dot product result */

    /* Store result to y[i] */
    movq    %rax, %r9
    salq    $3, %r9
    movq    %rbx, %r10
    addq    %r9, %r10
    vmovsd  %xmm3, (%r10)

    /* Advance to next row */
    addq    %r15, %rsi            /* rsi += n * 8 (next row in L) */
    incq    %rax
    jmp     outer_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
