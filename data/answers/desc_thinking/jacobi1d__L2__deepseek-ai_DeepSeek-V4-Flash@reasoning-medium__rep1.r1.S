/* jacobi1d.S - GNU assembler, AT&T syntax, x86-64 */

.text
.globl jacobi1d
.type jacobi1d, @function

/* void jacobi1d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/

jacobi1d:
    pushq %r12
    pushq %r13
    pushq %r14

    movq  %rdi, %r14          /* tsteps */
    movq  %rsi, %r10          /* n */
    movq  %rdx, %r12          /* A */
    movq  %rcx, %r13          /* B */

    leaq  -2(%r10), %r8       /* interior count = n - 2 */
    testq %r8, %r8
    jle   .Ldone

    movapd .Lvec_one_third(%rip), %xmm15
    movsd  .Lscalar_one_third(%rip), %xmm14

.Ltstep:
    /* B_i = (A_{i-1} + A_i + A_{i+1}) / 3 */
    movq  %r8, %r9
    subq  $1, %r9             /* n - 3: largest i for a vector pair */
    movq  $1, %rax            /* i = 1 */

    cmpq  %r9, %rax
    jg    .Ltail1

.Lpair_loop1:
    movq  %rax, %rcx
    shlq  $3, %rcx

    movupd -8(%r12,%rcx), %xmm0   /* A[i-1], A[i]   */
    movupd   (%r12,%rcx), %xmm1   /* A[i],   A[i+1] */
    movupd  8(%r12,%rcx), %xmm2   /* A[i+1], A[i+2] */

    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    mulpd %xmm15, %xmm0

    movupd %xmm0, (%r13,%rcx)     /* B[i], B[i+1] */

    addq  $2, %rax
    cmpq  %r9, %rax
    jle   .Lpair_loop1

.Ltail1:
    cmpq  %r8, %rax
    jg    .Lafter_pass1

    movq  %rax, %rcx
    shlq  $3, %rcx

    movsd -8(%r12,%rcx), %xmm0
    movsd   (%r12,%rcx), %xmm1
    movsd  8(%r12,%rcx), %xmm2

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm14, %xmm0

    movsd %xmm0, (%r13,%rcx)

.Lafter_pass1:

    /* A_i = (B_{i-1} + B_i + B_{i+1}) / 3 */
    movq  %r8, %r9
    subq  $1, %r9
    movq  $1, %rax

    cmpq  %r9, %rax
    jg    .Ltail2

.Lpair_loop2:
    movq  %rax, %rcx
    shlq  $3, %rcx

    movupd -8(%r13,%rcx), %xmm0   /* B[i-1], B[i]   */
    movupd   (%r13,%rcx), %xmm1   /* B[i],   B[i+1] */
    movupd  8(%r13,%rcx), %xmm2   /* B[i+1], B[i+2] */

    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0
    mulpd %xmm15, %xmm0

    movupd %xmm0, (%r12,%rcx)     /* A[i], A[i+1] */

    addq  $2, %rax
    cmpq  %r9, %rax
    jle   .Lpair_loop2

.Ltail2:
    cmpq  %r8, %rax
    jg    .Lafter_pass2

    movq  %rax, %rcx
    shlq  $3, %rcx

    movsd -8(%r13,%rcx), %xmm0
    movsd   (%r13,%rcx), %xmm1
    movsd  8(%r13,%rcx), %xmm2

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm14, %xmm0

    movsd %xmm0, (%r12,%rcx)

.Lafter_pass2:

    decq  %r14
    jnz   .Ltstep

.Ldone:
    popq  %r14
    popq  %r13
    popq  %r12
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.balign 16
.Lvec_one_third:
    .double 0.33333333333333333333, 0.33333333333333333333
.Lscalar_one_third:
    .double 0.33333333333333333333

.section .note.GNU-stack,"",@progbits
