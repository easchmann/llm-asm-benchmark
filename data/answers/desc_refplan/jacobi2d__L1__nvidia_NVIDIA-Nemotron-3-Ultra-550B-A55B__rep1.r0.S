.section .rodata
.align 32
const_0_2:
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

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Half-steps = 2 * tsteps */
    shlq    $1, %rdi

    /* Row stride in bytes = 8 * n */
    leaq    (%rsi,%rsi,8), %r13       /* %r13 = 9*n? Wait: 8*n. leaq (%rsi,%rsi,8) = 9*rsi. Mistake. */
    /* Correct: 8 * n */
    leaq    (,%rsi,8), %r13           /* %r13 = 8 * n */

    /* Broadcast 0.2 to ymm15 */
    vbroadcastsd const_0_2(%rip), %ymm15

    /* Vector loop limit: rax = 1 + ((n-2) & -4) */
    movq    %rsi, %rax
    subq    $2, %rax                  /* n-2 */
    andq    $-4, %rax                 /* round down to multiple of 4 */
    addq    $1, %rax                  /* 1 + ((n-2) & -4) */

    /* Row loop limit: r14 = n - 1 */
    movq    %rsi, %r14
    decq    %r14

.half_step_loop:
    /* Set up pointers for first interior row (i = 1) */
    /* Source matrix in rdx, destination in rcx */
    leaq    (%rdx,%r13), %r10         /* %r10 = source row 1 */
    movq    %rdx, %rbx                /* %rbx = source row 0 */
    leaq    (%rdx,%r13,2), %r12       /* %r12 = source row 2 */
    leaq    (%rcx,%r13), %r11         /* %r11 = dest row 1 */

    /* Row index i = 1 */
    movq    $1, %r8

.row_loop:
    /* Vector column loop: j from 1 while j < rax, step 4 */
    movq    $1, %r9

.vector_loop:
    cmpq    %rax, %r9
    jge     .scalar_loop

    /* Load 5 vectors: center, left, right, up, down */
    vmovupd (%r10,%r9,8), %ymm0               /* center */
    vmovupd -8(%r10,%r9,8), %ymm1             /* left */
    vmovupd 8(%r10,%r9,8), %ymm2              /* right */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0        /* up */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0        /* down */
    vmulpd  %ymm15, %ymm0, %ymm0              /* * 0.2 */
    vmovupd %ymm0, (%r11,%r9,8)               /* store */

    addq    $4, %r9
    jmp     .vector_loop

.scalar_loop:
    /* Scalar part: while j < n-1 (i.e. j <= n-2) */
    cmpq    %r14, %r9
    jge     .end_row

.scalar_body:
    movsd   (%r10,%r9,8), %xmm0               /* center */
    addsd   -8(%r10,%r9,8), %xmm0             /* left */
    addsd   8(%r10,%r9,8), %xmm0              /* right */
    addsd   (%rbx,%r9,8), %xmm0               /* up */
    addsd   (%r12,%r9,8), %xmm0               /* down */
    mulsd   const_0_2(%rip), %xmm0            /* * 0.2 */
    movsd   %xmm0, (%r11,%r9,8)               /* store */

    incq    %r9
    cmpq    %r14, %r9
    jl      .scalar_body

.end_row:
    /* Advance all row pointers by one row stride */
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11

    incq    %r8
    cmpq    %r14, %r8
    jl      .row_loop

    /* Swap source and destination matrices */
    movq    %rdx, %r9
    movq    %rcx, %rdx
    movq    %r9, %rcx

    /* Next half-step */
    decq    %rdi
    jnz     .half_step_loop

    /* Epilogue */
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
