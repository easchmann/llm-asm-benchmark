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

    /* Save integer arguments to callee-saved registers */
    movq    %rdi, %rbx            /* rbx = n */
    movq    %rdx, %r12            /* r12 = A */
    movq    %rcx, %r13            /* r13 = B */
    movq    %r8,  %r14            /* r14 = tmp */
    movq    %r9,  %r15            /* r15 = x */
    movq    56(%rsp), %rbp        /* rbp = y (stack slot after 6 pushes + ret addr) */

    /* Broadcast alpha (xmm0) and beta (xmm1) to full ymm registers */
    vpbroadcastsd   %xmm0, %ymm12         /* ymm12 = alpha (4 lanes) */
    vpbroadcastsd   %xmm1, %ymm13         /* ymm13 = beta  (4 lanes) */
    /* xmm12 and xmm13 now hold scalar alpha/beta in low 64 bits */

    /* Row stride in bytes: n * 8 */
    leaq    (%rbx,%rbx,3), %r8    /* r8 = n*8 */

    /* ============================================================
     * First matrix-vector multiplication: tmp = A * x
     * ============================================================ */
    xorq    %rcx, %rcx            /* i = 0 */
    movq    %r12, %rsi            /* rsi = current row of A */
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
    vmovupd (%r15,%rdi,8), %ymm2      /* load 4 doubles from x */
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
    mulsd   (%r15,%rdi,8), %xmm4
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
    movsd   %xmm0, (%r14,%rcx,8)      /* tmp[i] = sum */

    incq    %rcx
    addq    %r8, %rsi                 /* advance to next row */
    jmp     .outer_A
.done_A:

    /* ============================================================
     * Scale tmp by alpha into y: y = alpha * tmp
     * ============================================================ */
    xorq    %rcx, %rcx            /* index = 0 */
    movq    %r14, %rsi            /* rsi = tmp */
    movq    %rbp, %rdi            /* rdi = y */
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
    movq    %r13, %rsi            /* rsi = current row of B */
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
    vmovupd (%r15,%rdi,8), %ymm2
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
    mulsd   (%r15,%rdi,8), %xmm4
    addsd   %xmm4, %xmm3
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .scalar_B

.store_B:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)      /* tmp[i] = B*x */

    incq    %rcx
    addq    %r8, %rsi
    jmp     .outer_B
.done_B:

    /* ============================================================
     * Accumulate beta * tmp into y: y += beta * tmp
     * ============================================================ */
    xorq    %rcx, %rcx
    movq    %r14, %rsi            /* rsi = tmp */
    movq    %rbp, %rdi            /* rdi = y */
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
