.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to non-volatile registers */
    movq    %rdi, %rbx        /* tsteps */
    movq    %rsi, %rbp        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    /* Quick exit if tsteps == 0 or n < 3 */
    testq   %rbx, %rbx
    jz      .Lreturn
    cmpq    $3, %rbp
    jl      .Lreturn

    /* Precompute constants */
    leaq    -2(%rbp), %r14    /* interior_count = n-2 */
    leaq    -5(%rbp), %r15    /* vec_limit = n-5 (last i for vectorized loop) */

    /* Load 1.0/3.0 into ymm14 (broadcast to all 4 lanes) */
    vmovsd  .LC_one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm14

    /* Main loop over tsteps */
.Ltsteps_loop:
    /* ---------- Update B from A ---------- */
    /* Vectorized part: i = 1 .. vec_limit, step 4 */
    movq    $1, %r8           /* i = 1 */
    cmpq    %r15, %r8
    jg      .Lscalar_B        /* skip if vec_limit < 1 */

.Lvec_B_loop:
    /* Address of A[i] */
    leaq    (%r12,%r8,8), %rax
    /* Load three overlapping vectors: A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    vmovupd -8(%rax), %ymm0
    vmovupd (%rax), %ymm1
    vmovupd 8(%rax), %ymm2
    /* Sum and scale */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    /* Store to B[i..i+3] */
    vmovupd %ymm0, (%r13,%r8,8)

    addq    $4, %r8
    cmpq    %r15, %r8
    jle     .Lvec_B_loop

    /* Scalar cleanup for B */
.Lscalar_B:
    movq    %rbp, %rax
    subq    $2, %rax          /* rax = n-2 */
    cmpq    %rax, %r8
    jg      .Lupdate_A        /* no scalar work needed */

.Lscalar_B_loop:
    vmovsd  -8(%r12,%r8,8), %xmm0   /* A[i-1] */
    vaddsd  (%r12,%r8,8), %xmm0, %xmm0
    vaddsd  8(%r12,%r8,8), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r8,8)     /* B[i] */
    incq    %r8
    cmpq    %rax, %r8
    jle     .Lscalar_B_loop

    /* ---------- Update A from B ---------- */
.Lupdate_A:
    /* Vectorized part */
    movq    $1, %r8
    cmpq    %r15, %r8
    jg      .Lscalar_A

.Lvec_A_loop:
    leaq    (%r13,%r8,8), %rax   /* address of B[i] */
    vmovupd -8(%rax), %ymm0
    vmovupd (%rax), %ymm1
    vmovupd 8(%rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8,8)   /* store to A[i..i+3] */

    addq    $4, %r8
    cmpq    %r15, %r8
    jle     .Lvec_A_loop

    /* Scalar cleanup for A */
.Lscalar_A:
    movq    %rbp, %rax
    subq    $2, %rax          /* rax = n-2 */
    cmpq    %rax, %r8
    jg      .Ltsteps_next

.Lscalar_A_loop:
    vmovsd  -8(%r13,%r8,8), %xmm0
    vaddsd  (%r13,%r8,8), %xmm0, %xmm0
    vaddsd  8(%r13,%r8,8), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r8,8)
    incq    %r8
    cmpq    %rax, %r8
    jle     .Lscalar_A_loop

    /* Next time step */
.Ltsteps_next:
    decq    %rbx
    jnz     .Ltsteps_loop

.Lreturn:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
.LC_one_third:
    .quad 0x3FD5555555555555   /* 1.0/3.0 as double */

.section .note.GNU-stack,"",@progbits
