/* jacobi1d.S
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * SSE2 implementation of the 1D Jacobi stencil update.
 *
 * repeat tsteps times:
 *   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
 *   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3
 *
 * System V AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    /* If n < 3, there is nothing to update (loop range 1..n-2 empty). */
    cmpq    $3, %rsi
    jl      .Ldone

    /* If tsteps < 1, nothing to do. */
    cmpq    $1, %rdi
    jl      .Ldone

    /* Save callee-saved regs we use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rdi, %r15      /* r15 = tsteps counter */
    movq    %rsi, %r14      /* r14 = n */
    movq    %rdx, %r12      /* r12 = A pointer */
    movq    %rcx, %r13      /* r13 = B pointer */

    /* count = n - 2 : number of elements to update (indices 1..n-2) */
    movq    %r14, %r8
    subq    $2, %r8         /* r8 = count */
    /* r8 is >=1 since n>=3 */

    /* broadcast constant 1/3 into xmm15 */
    movq    $0x3FD5555555555555, %rax   /* double 1/3 bit pattern */
    movq    %rax, %xmm15
    movlhps %xmm15, %xmm15   /* duplicate into both lanes -> xmm15 = {1/3,1/3} */

.Ltstep_loop:
    /* ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ---- */
    movq    $1, %r9          /* i = 1 */
    movq    %r8, %r10
    /* process in groups of 2 doubles while possible */
.Lphase1_vec:
    /* need i+1 <= n-2, i.e. we process pairs (i, i+1) as long as i+1 <= n-2 */
    movq    %r14, %r11
    subq    $3, %r11         /* r11 = n-3 : last i such that i+1 <= n-2 */
    cmpq    %r11, %r9
    jg      .Lphase1_scalar

    /* load A[i-1..i], A[i..i+1], A[i+1..i+2] as unaligned pairs */
    leaq    -8(%r12,%r9,8), %rax   /* &A[i-1] */
    movupd  (%rax), %xmm0           /* A[i-1], A[i] */
    movupd  8(%rax), %xmm1          /* A[i], A[i+1] */
    movupd  16(%rax), %xmm2         /* A[i+1], A[i+2] */
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    mulpd   %xmm15, %xmm0
    movupd  %xmm0, (%rcx,%r9,8)     /* wait: need B base, use r13 */
    /* fix: store to B[i] */
    movupd  %xmm0, (%r13,%r9,8)

    addq    $2, %r9
    jmp     .Lphase1_vec

.Lphase1_scalar:
    cmpq    %r8, %r9
    jg      .Lphase1_done
    /* scalar remainder loop for i in [r9 .. r8] */
.Lphase1_scalar_loop:
    movsd   -8(%r12,%r9,8), %xmm0   /* A[i-1] */
    addsd   (%r12,%r9,8), %xmm0     /* + A[i] */
    addsd   8(%r12,%r9,8), %xmm0    /* + A[i+1] */
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r13,%r9,8)
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lphase1_scalar_loop
.Lphase1_done:

    /* ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ---- */
    movq    $1, %r9
.Lphase2_vec:
    movq    %r14, %r11
    subq    $3, %r11
    cmpq    %r11, %r9
    jg      .Lphase2_scalar

    leaq    -8(%r13,%r9,8), %rax
    movupd  (%rax), %xmm0
    movupd  8(%rax), %xmm1
    movupd  16(%rax), %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    mulpd   %xmm15, %xmm0
    movupd  %xmm0, (%r12,%r9,8)

    addq    $2, %r9
    jmp     .Lphase2_vec

.Lphase2_scalar:
    cmpq    %r8, %r9
    jg      .Lphase2_done
.Lphase2_scalar_loop:
    movsd   -8(%r13,%r9,8), %xmm0
    addsd   (%r13,%r9,8), %xmm0
    addsd   8(%r13,%r9,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%r9,8)
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lphase2_scalar_loop
.Lphase2_done:

    decq    %r15
    jnz     .Ltstep_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d
