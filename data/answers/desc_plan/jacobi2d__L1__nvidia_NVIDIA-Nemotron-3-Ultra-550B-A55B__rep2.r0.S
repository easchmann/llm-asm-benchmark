.section .rodata
.align 8
.Lc02:
    .double 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment:
       RBX = tsteps (outer loop counter)
       RBP = n
       R12 = base pointer of A
       R13 = base pointer of B
       R14 = row stride in bytes (n * 8)
       R15 = row index i (1 .. n-2)
    */
    movq    %rdi, %rbx        /* tsteps */
    movq    %rsi, %rbp        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    /* Compute row stride: n * 8 */
    leaq    (%rbp,%rbp,4), %r14   /* r14 = n * 5 */
    shlq    $3, %r14               /* r14 = n * 40? No, better: leaq (%rbp, %rbp, 3), %r14? Let's do properly */
    /* Actually: n * 8 = n << 3. Use lea: leaq (%rbp, %rbp, 3) -> n*4? No. */
    /* Better: movq %rbp, %r14; shlq $3, %r14 */
    movq    %rbp, %r14
    shlq    $3, %r14               /* r14 = n * 8 */

    /* Compute interior width: n - 2 */
    leaq    -2(%rbp), %rax         /* rax = n - 2 */
    movq    %rax, %rcx
    shrq    $2, %rcx               /* rcx = (n-2) / 4 (vector iteration count per row) */
    andq    $3, %rax               /* rax = (n-2) % 4 (remainder count per row) */
    movq    %rax, %rdx             /* rdx = remainder */

    /* Load constant 0.2 and broadcast to YMM15 */
    vmovsd  .Lc02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    /* Test tsteps */
    testq   %rbx, %rbx
    jz      .L_epilogue

.L_tstep_loop:
    /* ==================== PHASE 1: compute B from A ==================== */
    /* Initialize row pointers for i = 1:
       RSI = A row 0 (prev)
       RDI = A row 1 (current)
       R8  = A row 2 (next)
       R9  = B row 1 (dest)
    */
    movq    %r12, %rsi            /* A + 0 * stride */
    leaq    (%r12,%r14), %rdi     /* A + 1 * stride */
    leaq    (%r12,%r14,2), %r8    /* A + 2 * stride */
    leaq    (%r13,%r14), %r9      /* B + 1 * stride */

    /* Row loop for phase 1 */
    movq    $1, %r15              /* i = 1 */
    leaq    -2(%rbp), %rax        /* limit = n-2 */

.L_i_loop_p1:
    cmpq    %rax, %r15
    jg      .L_phase1_done

    /* Vector loop: process 4 doubles per iteration */
    movq    %rcx, %r11            /* vector counter */
    testq   %r11, %r11
    jz      .L_scalar_loop_p1
    movq    $8, %r10              /* byte offset for j=1 */

.L_vec_loop_p1:
    /* Load center, left, right, up, down */
    vmovupd (%rdi,%r10), %ymm0            /* center A[i][j..j+3] */
    vmovupd -8(%rdi,%r10), %ymm1          /* left   A[i][j-1..j+2] */
    vmovupd 8(%rdi,%r10), %ymm2           /* right  A[i][j+1..j+4] */
    vmovupd (%rsi,%r10), %ymm3            /* up     A[i-1][j..j+3] */
    vmovupd (%r8,%r10), %ymm4             /* down   A[i+1][j..j+3] */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0          /* multiply by 0.2 */

    vmovupd %ymm0, (%r9,%r10)             /* store to B[i][j..j+3] */

    addq    $32, %r10                     /* advance 4 doubles = 32 bytes */
    decq    %r11
    jnz     .L_vec_loop_p1

    /* Scalar remainder loop (1-3 elements) */
    movq    %rdx, %r11            /* remainder counter */
    testq   %r11, %r11
    jz      .L_next_row_p1

.L_scalar_loop_p1:
    vmovsd  (%rdi,%r10), %xmm0            /* center */
    vmovsd  -8(%rdi,%r10), %xmm1          /* left */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rdi,%r10), %xmm1           /* right */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rsi,%r10), %xmm1            /* up */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r8,%r10), %xmm1             /* down */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0          /* *0.2 (low 64 bits of ymm15) */
    vmovsd  %xmm0, (%r9,%r10)             /* store */

    addq    $8, %r10
    decq    %r11
    jnz     .L_scalar_loop_p1

.L_next_row_p1:
    /* Advance row pointers by one stride */
    addq    %r14, %rsi
    addq    %r14, %rdi
    addq    %r14, %r8
    addq    %r14, %r9
    incq    %r15
    jmp     .L_i_loop_p1

.L_phase1_done:

    /* ==================== PHASE 2: compute A from B ==================== */
    /* Initialize row pointers for i = 1:
       RSI = B row 0 (prev)
       RDI = B row 1 (current)
       R8  = B row 2 (next)
       R9  = A row 1 (dest)
    */
    movq    %r13, %rsi            /* B + 0 * stride */
    leaq    (%r13,%r14), %rdi     /* B + 1 * stride */
    leaq    (%r13,%r14,2), %r8    /* B + 2 * stride */
    leaq    (%r12,%r14), %r9      /* A + 1 * stride */

    movq    $1, %r15              /* i = 1 */

.L_i_loop_p2:
    cmpq    %rax, %r15
    jg      .L_phase2_done

    movq    %rcx, %r11
    testq   %r11, %r11
    jz      .L_scalar_loop_p2
    movq    $8, %r10

.L_vec_loop_p2:
    vmovupd (%rdi,%r10), %ymm0
    vmovupd -8(%rdi,%r10), %ymm1
    vmovupd 8(%rdi,%r10), %ymm2
    vmovupd (%rsi,%r10), %ymm3
    vmovupd (%r8,%r10), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%r9,%r10)

    addq    $32, %r10
    decq    %r11
    jnz     .L_vec_loop_p2

    movq    %rdx, %r11
    testq   %r11, %r11
    jz      .L_next_row_p2

.L_scalar_loop_p2:
    vmovsd  (%rdi,%r10), %xmm0
    vmovsd  -8(%rdi,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rdi,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rsi,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r8,%r10), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10)

    addq    $8, %r10
    decq    %r11
    jnz     .L_scalar_loop_p2

.L_next_row_p2:
    addq    %r14, %rsi
    addq    %r14, %rdi
    addq    %r14, %r8
    addq    %r14, %r9
    incq    %r15
    jmp     .L_i_loop_p2

.L_phase2_done:

    /* Decrement tsteps and loop */
    decq    %rbx
    jnz     .L_tstep_loop

.L_epilogue:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
