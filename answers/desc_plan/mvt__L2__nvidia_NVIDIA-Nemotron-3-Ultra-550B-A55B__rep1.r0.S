.globl mvt
.type mvt, @function

mvt:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Copy arguments to callee-saved registers */
    movq    %rdi, %rbp          /* n */
    movq    %rsi, %r12          /* x1 */
    movq    %rdx, %r13          /* x2 */
    movq    %rcx, %r14          /* y_1 */
    movq    %r8,  %r15          /* y_2 */
    movq    %r9,  %rbx          /* A */

    /* row_stride = n * 8 */
    movq    %rbp, %r8
    shlq    $3, %r8             /* %r8 = row_stride in bytes */

    /* n_vec = n / 4, rem = n % 4 */
    movq    %rbp, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                /* rax = n/4, rdx = n%4 */
    movq    %rax, %r10          /* n_vec */
    movq    %rdx, %r11          /* rem */

    /* ================================================================
     * First loop: x1 = x1 + A * y_1
     * Outer loop over rows i = 0..n-1
     * ================================================================ */
    xorq    %r9, %r9            /* i = 0 */
    movq    %rbx, %rax          /* row_base = A */

.loop1_outer:
    vxorpd  %ymm0, %ymm0, %ymm0 /* clear accumulator */

    /* Vector inner loop (4 doubles per iteration) */
    xorq    %rsi, %rsi          /* j = 0 */
.loop1_vec:
    vmovupd (%rax,%rsi,8), %ymm1     /* load 4 doubles from A row */
    vmovupd (%r14,%rsi,8), %ymm2     /* load 4 doubles from y_1 */
    vmulpd  %ymm1, %ymm2, %ymm3      /* multiply */
    vaddpd  %ymm3, %ymm0, %ymm0      /* accumulate */
    addq    $32, %rsi                /* j += 4 (32 bytes) */
    cmpq    %r10, %rsi
    jl      .loop1_vec

    /* Horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Scalar remainder loop */
    movq    %r11, %rcx
    testq   %rcx, %rcx
    jz      .loop1_remainder_done

    leaq    (%rax,%r10,8), %rdx     /* row_base + n_vec*4*8 */
    leaq    (%r14,%r10,8), %rsi     /* y_1 + n_vec*4*8 */
.loop1_remainder:
    movsd   (%rdx), %xmm1
    mulsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .loop1_remainder

.loop1_remainder_done:
    /* Add accumulator to x1[i] */
    addsd   %xmm0, (%r12,%r9,8)

    /* Next row */
    addq    %r8, %rax               /* row_base += row_stride */
    incq    %r9
    cmpq    %rbp, %r9
    jl      .loop1_outer

    /* ================================================================
     * Second loop: x2 = x2 + A^T * y_2 (rank-1 update)
     * Outer loop over i = 0..n-1, inner loop over contiguous chunks of x2
     * ================================================================ */
    xorq    %r9, %r9            /* i = 0 */
    movq    %rbx, %rax          /* row_base = A */

.loop2_outer:
    /* Broadcast y_2[i] to all lanes of ymm3 */
    vbroadcastsd (%r15,%r9,8), %ymm3

    /* Vector inner loop: x2 += y_2[i] * A[i][j:j+4] */
    xorq    %rsi, %rsi          /* j = 0 */
.loop2_vec:
    vmovupd (%rax,%rsi,8), %ymm1     /* load 4 doubles from A row i */
    vmovupd (%r13,%rsi,8), %ymm2     /* load 4 doubles from x2 */
    vmulpd  %ymm3, %ymm1, %ymm1      /* y_2[i] * A[i][j:j+4] */
    vaddpd  %ymm1, %ymm2, %ymm2      /* x2[j:j+4] += ... */
    vmovupd %ymm2, (%r13,%rsi,8)     /* store back to x2 */
    addq    $32, %rsi                /* j += 4 */
    cmpq    %r10, %rsi
    jl      .loop2_vec

    /* Scalar remainder loop */
    movq    %r11, %rcx
    testq   %rcx, %rcx
    jz      .loop2_remainder_done

    leaq    (%rax,%r10,8), %rdx     /* row_base + n_vec*4*8 */
    leaq    (%r13,%r10,8), %rsi     /* x2 + n_vec*4*8 */
    /* xmm3 already holds y_2[i] (low 64 bits of ymm3) */
.loop2_remainder:
    movsd   (%rdx), %xmm1           /* A[i][j] */
    mulsd   %xmm3, %xmm1            /* * y_2[i] */
    addsd   (%rsi), %xmm1           /* + x2[j] */
    movsd   %xmm1, (%rsi)           /* store back */
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .loop2_remainder

.loop2_remainder_done:
    /* Next row */
    addq    %r8, %rax               /* row_base += row_stride */
    incq    %r9
    cmpq    %rbp, %r9
    jl      .loop2_outer

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
