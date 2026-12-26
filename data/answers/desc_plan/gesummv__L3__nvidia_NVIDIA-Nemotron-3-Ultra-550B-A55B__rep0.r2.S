.section .text
.align 16
.globl gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments to callee-saved registers per System V AMD64 ABI:
     *   rdi = n (1st, integer)
     *   xmm0 = alpha (2nd, double)
     *   xmm1 = beta  (3rd, double)
     *   rcx = A (4th, pointer)
     *   r8  = B (5th, pointer)
     *   r9  = tmp (6th, pointer)
     *   [rsp+8]  = x (7th, pointer) at function entry
     *   [rsp+16] = y (8th, pointer) at function entry
     * After 6 pushes (48 bytes), stack args are at [rsp+56] and [rsp+64].
     */
    movq    %rdi, %rbx            /* rbx = n */
    movq    %rcx, %r14            /* r14 = A */
    movq    %r8,  %r15            /* r15 = B */
    movq    %r9,  %rbp            /* rbp = tmp */
    movq    56(%rsp), %r10        /* r10 = x (7th arg) */
    movq    64(%rsp), %r11        /* r11 = y (8th arg) */

    /* Broadcast alpha (xmm0) and beta (xmm1) to full ymm registers */
    vbroadcastsd   %xmm0, %ymm12         /* ymm12 = alpha (4 lanes) */
    vbroadcastsd   %xmm1, %ymm13         /* ymm13 = beta  (4 lanes) */
    /* xmm12 and xmm13 now hold scalar alpha/beta in low 64 bits (same as xmm0/xmm1) */

    /* Row stride in bytes: n * 8 */
    leaq    (,%rbx,8), %r8      /* r8 = n*8 */

    /* ============================================================
     * First matrix-vector multiplication: tmp = A * x
     * ============================================================ */
    xorq    %rcx, %rcx            /* i = 0 */
    movq    %r14, %rsi            /* rsi = current row of A */
.outer_A:
    cmpq    %rbx, %rcx
    jge     .done_A

    vxorpd  %ymm0, %ymm0, %ymm0   /* clear accumulator */
    xorq    %rdi, %rdi            /* j = 0 */
    movq    %rbx, %r9
    subq    $4, %r9               /* r9 = n-4 */
    js      .remainder_A          /* if n < 4, skip vector loop */

.vector_A:
    vmovupd (%rsi,%rdi,8), %ymm1      /* load 4 doubles from A row */
    vmovupd (%r10,%rdi,8), %ymm2      /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm1, %ymm3       /* multiply */
    vaddpd  %ymm3, %ymm0, %ymm0       /* accumulate */
    addq    $4, %rdi
    cmpq    %r9, %rdi
    jle     .vector_A

.remainder_A:
    vxorpd  %xmm3, %xmm3, %xmm3       /* scalar remainder sum */
    cmpq    %rbx, %rdi
    jge     .store_A

.scalar_A:
    movsd   (%rsi,%rdi,8), %xmm4
    mulsd   (%r10,%rdi,8), %xmm4
    addsd   %xmm4, %xmm3
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .scalar_A

.store_A:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm3, %xmm0              /* add scalar remainder */
    movsd   %xmm0, (%rbp,%rcx,8)      /* tmp[i] = sum */

    incq    %rcx
    addq    %r8, %rsi                 /* advance to next row */
    jmp     .outer_A
.done_A:

    /* ============================================================
     * Scale tmp by alpha into y: y = alpha * tmp
     * ============================================================ */
    xorq    %rcx, %rcx            /* index = 0 */
    movq    %rbp, %rsi            /* rsi = tmp */
    movq    %r11, %rdi            /* rdi = y */
    movq    %rbx, %r9
    subq    $4, %r9               /* r9 = n-4 */
    js      .scale_rem_A

.scale_vec_A:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd  %ymm12, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %r9, %rcx
    jle     .scale_vec_A

.scale_rem_A:
    cmpq    %rbx, %rcx
    jge     .done_scale_A
    movsd   (%rsi,%rcx,8), %xmm0
    mulsd   %xmm12, %xmm0         /* xmm12 = alpha scalar */
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .scale_rem_A
.done_scale_A:

    /* ============================================================
     * Second matrix-vector multiplication: tmp = B * x
     * ============================================================ */
    xorq    %rcx, %rcx            /* i = 0 */
    movq    %r15, %rsi            /* rsi = current row of B */
.outer_B:
    cmpq    %rbx, %rcx
    jge     .done_B

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdi, %rdi
    movq    %rbx, %r9
    subq    $4, %r9
    js      .remainder_B

.vector_B:
    vmovupd (%rsi,%rdi,8), %ymm1
    vmovupd (%r10,%rdi,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rdi
    cmpq    %r9, %rdi
    jle     .vector_B

.remainder_B:
    vxorpd  %xmm3, %xmm3, %xmm3
    cmpq    %rbx, %rdi
    jge     .store_B

.scalar_B:
    movsd   (%rsi,%rdi,8), %xmm4
    mulsd   (%r10,%rdi,8), %xmm4
    addsd   %xmm4, %xmm3
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .scalar_B

.store_B:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rbp,%rcx,8)      /* tmp[i] = B*x */

    incq    %rcx
    addq    %r8, %rsi
    jmp     .outer_B
.done_B:

    /* ============================================================
     * Accumulate beta * tmp into y: y += beta * tmp
     * ============================================================ */
    xorq    %rcx, %rcx
    movq    %rbp, %rsi            /* rsi = tmp */
    movq    %r11, %rdi            /* rdi = y */
    movq    %rbx, %r9
    subq    $4, %r9
    js      .add_rem

.add_vec:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd (%rdi,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %r9, %rcx
    jle     .add_vec

.add_rem:
    cmpq    %rbx, %rcx
    jge     .done_add
    movsd   (%rsi,%rcx,8), %xmm0
    mulsd   %xmm13, %xmm0         /* xmm13 = beta scalar */
    addsd   (%rdi,%rcx,8), %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .add_rem
.done_add:

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
