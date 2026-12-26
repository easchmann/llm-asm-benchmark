.section .rodata
CONST_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Compute row_stride = 8 * n */
    leaq    (%rsi,%rsi,8), %r13        /* r13 = 9*n? Wait: 8*n = n*8. leaq (%rsi,%rsi,8) -> rsi + 8*rsi = 9*rsi. That's wrong. */
    /* Correct: leaq (,%rsi,8), %r13 */
    leaq    (,%rsi,8), %r13            /* r13 = 8 * n */

    /* Compute vector_end = 1 + ((n - 2) & -4) */
    movq    %rsi, %r14
    subq    $2, %r14
    andq    $-4, %r14
    addq    $1, %r14

    /* Compute n_minus_1 = n - 1 */
    movq    %rsi, %r15
    decq    %r15

    /* Broadcast 0.2 to ymm15 */
    vbroadcastsd    CONST_0_2(%rip), %ymm15

    /* Total half-steps = 2 * tsteps */
    shlq    $1, %rdi

.half_step_loop:
    /* Set up row pointers for i = 1 */
    /* Source row i (r10) = rdx + row_stride */
    movq    %rdx, %r10
    addq    %r13, %r10
    /* Source row i-1 (rbx) = rdx */
    movq    %rdx, %rbx
    /* Source row i+1 (r12) = rdx + 2*row_stride */
    movq    %rdx, %r12
    addq    %r13, %r12
    addq    %r13, %r12
    /* Destination row i (r11) = rcx + row_stride */
    movq    %rcx, %r11
    addq    %r13, %r11

    /* Row index i = 1 */
    movq    $1, %r8

.row_loop:
    /* Column index j = 1 */
    movq    $1, %r9

.vector_loop:
    cmpq    %r14, %r9
    jge     .scalar_loop

    /* Vectorized computation for 4 doubles (AVX, 256-bit) */
    /* Address of center element in row i: r10 + 8*r9 */
    leaq    (%r10,%r9,8), %rax
    vmovupd (%rax), %ymm0                 /* center */
    vaddpd  -8(%rax), %ymm0, %ymm0        /* left */
    vaddpd  8(%rax), %ymm0, %ymm0         /* right */

    /* Row i-1 (rbx) same column */
    leaq    (%rbx,%r9,8), %rax
    vaddpd  (%rax), %ymm0, %ymm0

    /* Row i+1 (r12) same column */
    leaq    (%r12,%r9,8), %rax
    vaddpd  (%rax), %ymm0, %ymm0

    /* Multiply by 0.2 */
    vmulpd  %ymm15, %ymm0, %ymm0

    /* Store to destination row i (r11) */
    leaq    (%r11,%r9,8), %rax
    vmovupd %ymm0, (%rax)

    addq    $4, %r9
    jmp     .vector_loop

.scalar_loop:
    cmpq    %r15, %r9
    jge     .next_row

    /* Scalar computation for one double */
    vmovsd  (%r10,%r9,8), %xmm0           /* center */
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0  /* left */
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0   /* right */
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0    /* row i-1 */
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0    /* row i+1 */
    vmulsd  %xmm15, %xmm0, %xmm0          /* multiply by 0.2 (low 64 bits of ymm15) */
    vmovsd  %xmm0, (%r11,%r9,8)           /* store */

    incq    %r9
    jmp     .scalar_loop

.next_row:
    /* Advance row pointers by row_stride */
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11

    incq    %r8
    cmpq    %r15, %r8
    jl      .row_loop

    /* Swap source (rdx) and destination (rcx) for next half-step */
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    /* Decrement half-step counter */
    decq    %rdi
    jnz     .half_step_loop

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
