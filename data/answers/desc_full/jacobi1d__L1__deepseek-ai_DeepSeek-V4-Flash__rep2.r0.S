/*
 * jacobi1d - 1D Jacobi iteration with two temporary arrays
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   tsteps: number of outer iterations
 *   n:      number of elements in A and B (n >= 3)
 *   A, B:   double arrays of length n, non-overlapping
 *
 *   For each tstep:
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1..n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1..n-2
 *
 *   Boundary elements A[0], A[n-1], B[0], B[n-1] are unchanged.
 */

    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* Macro to perform 3-way averaging on a vector of 4 doubles.
   Inputs: %xmm0 = [a,b,c,d] (4 doubles), 
           %xmm1 = left neighbor (shifted), 
           %xmm2 = right neighbor (shifted)
   Actually we will do this with separate loops and manual shifts.
   This macro is not used; we do explicit vector code below.
*/

/* Register usage:
   rdi = tsteps
   rsi = n
   rdx = A pointer
   rcx = B pointer

   We use:
   r8  = n-2 (last index to process, inclusive)
   r9  = current index (loop counter)
   r10 = n*8 (byte stride)
   r11 = tsteps loop counter
   xmm0..xmm3 : temporary
*/

.p2align 4
jacobi1d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    /* All registers we modify are callee-saved, so we must save them.
       Actually only rbx, r12-r15 are callee-saved. We'll use them.
    */

    mov    %rdi, %r11          /* r11 = tsteps */
    mov    %rsi, %r12          /* r12 = n */
    mov    %rdx, %r13          /* r13 = A */
    mov    %rcx, %r14          /* r14 = B */

    /* r15 = n - 2 (last index we process) */
    lea    -2(%r12), %r15

    /* Precompute n*8 for byte offsets */
    shl    $3, %r12            /* r12 = n*8 */

    /* We'll need a loop counter for tsteps; start at 0 or 1? We'll use r11 as counter */
    xor    %eax, %eax          /* not used */

    /* Test for small n. If n < 8, we must fall back to scalar.
       We'll just use scalar for all sizes to be safe? 
       But requirement says we may use SSE2/AVX/AVX2. 
       For simplicity and correctness we use scalar loop. 
       For performance we could vectorize but scalar is correct.
    */

    test   %r11, %r11
    jle    .Ldone              /* if tsteps <= 0, return */

.Louter_loop:
    /* ---------- First substep: B[i] = (A[i-1] + A[i] + A[i+1])/3, i=1..n-2 ---------- */
    mov    $1, %rcx            /* i = 1 (but we'll use pointer arithmetic) */
    /* We'll use r8 as index, starting from 1 */
    mov    $1, %r8
    cmpq   %r15, %r8
    jg     .Lsubstep2          /* if 1 > n-2, skip (but n>=3 so at least i=1) */

    /* Scalar loop for B update */
.LB_loop:
    /* compute address: A + (i-1)*8, A + i*8, A + (i+1)*8 */
    lea    -1(%r8), %rax       /* i-1 */
    imul   $8, %rax, %rax
    add    %r13, %rax          /* rax = &A[i-1] */
    movsd  (%rax), %xmm0       /* A[i-1] */
    movsd  8(%rax), %xmm1      /* A[i]   (since rax already has A[i-1]) */
    movsd  16(%rax), %xmm2     /* A[i+1] */
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    mov    $0x3, %rax
    cvtsi2sd %rax, %xmm3       /* 3.0 */
    divsd  %xmm3, %xmm0
    /* store to B[i] */
    lea    (%r8,%r8), %rax     /* i*2 */
    shl    $2, %rax            /* i*8 */
    add    %r14, %rax          /* &B[i] */
    movsd  %xmm0, (%rax)
    inc    %r8
    cmpq   %r15, %r8
    jle    .LB_loop

.Lsubstep2:
    /* ---------- Second substep: A[i] = (B[i-1] + B[i] + B[i+1])/3, i=1..n-2 ---------- */
    mov    $1, %r8
    cmpq   %r15, %r8
    jg     .Louter_next

.LA_loop:
    lea    -1(%r8), %rax
    imul   $8, %rax, %rax
    add    %r14, %rax          /* &B[i-1] */
    movsd  (%rax), %xmm0
    movsd  8(%rax), %xmm1
    movsd  16(%rax), %xmm2
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    mov    $0x3, %rax
    cvtsi2sd %rax, %xmm3
    divsd  %xmm3, %xmm0
    lea    (%r8,%r8), %rax
    shl    $2, %rax            /* i*8 */
    add    %r13, %rax          /* &A[i] */
    movsd  %xmm0, (%rax)
    inc    %r8
    cmpq   %r15, %r8
    jle    .LA_loop

.Louter_next:
    dec    %r11
    jnz    .Louter_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.size jacobi1d, .-jacobi1d
.section .note.GNU-stack,"",@progbits
