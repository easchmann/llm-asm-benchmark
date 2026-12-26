/* x86-64 assembly implementation of jacobi1d.
   AT&T syntax, System V calling convention.
   Uses AVX2 for vectorized interior loops with scalar remainder. */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    /* Save callee-saved registers. */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in non-volatile registers. */
    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* t = 0 */
    xorl    %ebx, %ebx

.Ltloop:
    cmpq    %r12, %rbx          /* if t >= tsteps, done */
    jge     .Ldone

    /* Pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 */
    movq    $1, %r8             /* start */
    movq    %r13, %r9
    subq    $2, %r9             /* end = n-2 */
    movq    %r8, %r10           /* i = start */

    /* Check if vector (4 elements) possible */
    movq    %r9, %r11
    subq    %r10, %r11
    cmpq    $3, %r11
    jl      .Lscalar_B

.Lvec_B:
    /* Load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    vmovupd -8(%r14,%r10,8), %ymm0
    vmovupd (%r14,%r10,8), %ymm1
    vmovupd 8(%r14,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .Lone_thirds(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r10,8)   /* store B[i..i+3] */

    addq    $4, %r10
    movq    %r9, %r11
    subq    %r10, %r11
    cmpq    $3, %r11
    jge     .Lvec_B

.Lscalar_B:
    cmpq    %r9, %r10
    jg      .Lafter_B
.Lscalar_B_loop:
    movsd   -8(%r14,%r10,8), %xmm0
    addsd   (%r14,%r10,8), %xmm0
    addsd   8(%r14,%r10,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r15,%r10,8)
    incq    %r10
    cmpq    %r9, %r10
    jle     .Lscalar_B_loop

.Lafter_B:

    /* Pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 */
    movq    $1, %r8
    movq    %r13, %r9
    subq    $2, %r9
    movq    %r8, %r10

    movq    %r9, %r11
    subq    %r10, %r11
    cmpq    $3, %r11
    jl      .Lscalar_A

.Lvec_A:
    vmovupd -8(%r15,%r10,8), %ymm0
    vmovupd (%r15,%r10,8), %ymm1
    vmovupd 8(%r15,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .Lone_thirds(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r10,8)   /* store A[i..i+3] */

    addq    $4, %r10
    movq    %r9, %r11
    subq    %r10, %r11
    cmpq    $3, %r11
    jge     .Lvec_A

.Lscalar_A:
    cmpq    %r9, %r10
    jg      .Lafter_A
.Lscalar_A_loop:
    movsd   -8(%r15,%r10,8), %xmm0
    addsd   (%r15,%r10,8), %xmm0
    addsd   8(%r15,%r10,8), %xmm0
    mulsd   .Lone_third(%rip), %xmm0
    movsd   %xmm0, (%r14,%r10,8)
    incq    %r10
    cmpq    %r9, %r10
    jle     .Lscalar_A_loop

.Lafter_A:
    incq    %rbx
    jmp     .Ltloop

.Ldone:
    /* Restore callee-saved registers. */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align   32
.Lone_thirds:
    .double  0.33333333333333333333
    .double  0.33333333333333333333
    .double  0.33333333333333333333
    .double  0.33333333333333333333
.Lone_third:
    .double  0.33333333333333333333

    .size   jacobi1d, .-jacobi1d
