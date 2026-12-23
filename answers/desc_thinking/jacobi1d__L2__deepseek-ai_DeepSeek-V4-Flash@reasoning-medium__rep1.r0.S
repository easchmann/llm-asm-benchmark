/* jacobi1d.s - implementation of Jacobi 1D stencil in x86-64 AT&T syntax */

.text
.globl jacobi1d
.type jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
   parameters: rdi = tsteps, rsi = n, rdx = A, rcx = B
   The function performs tsteps iterations of the 3-point Jacobi stencil:
     B_i = (A_{i-1} + A_i + A_{i+1}) / 3
     A_i = (B_{i-1} + B_i + B_{i+1}) / 3
   for interior elements i = 1 .. n-2.
   Boundary elements (index 0 and n-1) are never written.
   Uses SSE2 for vectorised processing of two elements per iteration.
*/

jacobi1d:
    /* save callee-saved registers we will use */
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14          /* tsteps */
    movq %rsi, %r10          /* n */
    movq %rdx, %r12          /* A */
    movq %rcx, %r13          /* B */

    /* limit = n-2 (interior count) */
    leaq -2(%r10), %r8
    testq %r8, %r8
    jle .Ldone               /* nothing to do if n <= 2 */

    /* load constants */
    movapd .Lvec_one_third(%rip), %xmm15   /* vector {1/3, 1/3} */
    movsd  .Lscalar_one_third(%rip), %xmm14 /* scalar 1/3 */

.Ltstep:
    /* ---------- first sweep: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---------- */
    movq %r8, %r9
    subq $1, %r9             /* r9 = n-3, maximum i for vector pair */
    movq $1, %rax            /* i = 1 */

    /* vector pair loop (process i and i+1) */
    cmpq %r9, %rax
    jg .Ltail1
.Lpair_loop1:
    movq %rax, %rcx
    shlq $3, %rcx            /* rcx = i*8 */
    /* load three consecutive pairs of A */
    movupd -8(%r12,%rcx), %xmm0   /* (A[i-1], A[i])     */
    movupd   (%r12,%rcx), %xmm1   /* (A[i],   A[i+1])   */
    movupd  8(%r12,%rcx), %xmm2   /* (A[i+1], A[i+2])   */
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    mulpd %xmm15, %xmm0
    movupd %xmm0, (%r13,%rcx)     /* store to B[i], B[i+1] */
    addq $2, %rax
    cmpq %r9, %rax
    jle .Lpair_loop1

.Ltail1:
    /* scalar tail if one element remains */
    cmpq %r8, %rax
    jg .Lafter_pass1
    movq %rax, %rcx
    shlq $3, %rcx
    movsd -8(%r12,%rcx), %xmm0
    movsd   (%r12,%rcx), %xmm1
    movsd   8(%r12,%rcx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, (%r13,%rcx)

.Lafter_pass1:

    /* ---------- second sweep: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------- */
    movq %r8, %r9
    subq $1, %r9             /* r9 = n-3 */
    movq $1, %rax            /* i = 1 */

    cmpq %r9, %rax
    jg .Ltail2
.Lpair_loop2:
    movq %rax, %rcx
    shlq $3, %rcx
    movupd -8(%r13,%rcx), %xmm0   /* (B[i-1], B[i])   */
    movupd   (%r13,%rcx), %xmm1   /* (B[i],   B[i+1]) */
    movupd   8(%r13,%rcx), %xmm2  /* (B[i+1], B[i+2]) */
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    mulpd %xmm15, %xmm0
    movupd %xmm0, (%r12,%rcx)     /* store to A[i], A[i+1] */
    addq $2, %rax
    cmpq %r9, %rax
    jle .Lpair_loop2

.Ltail2:
    cmpq %r8, %rax
    jg .Lafter_pass2
    movq %rax, %rcx
    shlq $3, %rcx
    movsd -8(%r13,%rcx), %xmm0
    movsd   (%r13,%rcx), %xmm1
    movsd   8(%r13,%rcx), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, (%r12,%rcx)

.Lafter_pass2:

    /* next time step */
    decq %r14
    jnz .Ltstep

.Ldone:
    /* restore registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret

.section .rodata
.align 16
.Lvec_one_third:
    .double 0.3333333333333333, 0.3333333333333333
.Lscalar_one_third:
    .double 0.3333333333333333

.size jacobi1d, .-jacobi1d
