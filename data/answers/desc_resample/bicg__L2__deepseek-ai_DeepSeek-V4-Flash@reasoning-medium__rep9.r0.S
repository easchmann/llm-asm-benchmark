/* bicg: s = A^T * r, q = A * p */
    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Prologue: save callee-saved regs, set up frame */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved regs */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %rbx          /* s */
    movq    %r8,  %r15          /* q */
    movq    %r9,  %r10          /* p */

    /* Load r from stack: arg7 at 16(%rbp) */
    movq    16(%rbp), %r11      /* r */

    /* Zero out s[0..m-1] */
    xorps   %xmm0, %xmm0
    movq    %rbx, %rdi          /* s pointer */
    movq    %r12, %rsi          /* m */
.Lzero_s:
    testq   %rsi, %rsi
    jle     .Lzero_s_done
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jmp     .Lzero_s
.Lzero_s_done:

    /* Initialize row pointer and j counter */
    movq    %r14, %r9           /* row_ptr = A */
    xorq    %r8, %r8            /* j = 0 */

.Lj_loop:
    cmpq    %r13, %r8
    jge     .Ldone

    /* Broadcast r[j] to all four lanes */
    movsd   (%r11,%r8,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* Initialize accumulators for current row */
    vxorpd  %ymm0, %ymm0, %ymm0 /* q_acc vector */
    vxorpd  %xmm4, %xmm4, %xmm4 /* scalar tail sum */

    /* Set up inner loop pointers and remaining m */
    movq    %r9,  %rcx          /* A_i = row_ptr */
    movq    %r10, %rdx          /* p_i = p */
    movq    %rbx, %rsi          /* s_i = s */
    movq    %r12, %rdi          /* remaining = m */

    /* Vector loop: process 4 elements at a time */
    cmpq    $4, %rdi
    jl      .Ltail
.Li_loop4:
    vmovupd (%rcx), %ymm1       /* A_block */
    vmovupd (%rdx), %ymm2       /* p_block */
    vmovupd (%rsi), %ymm5       /* s_block */

    /* s_i += A_i * r[j] */
    vmulpd  %ymm1, %ymm3, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi)

    /* q_acc += A_i * p_i */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Advance pointers, decrement count */
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Li_loop4

.Ltail:
    /* Scalar tail for remaining elements (0..3) */
    testq   %rdi, %rdi
    jle     .Lreduce

.Ltail_loop:
    movsd   (%rcx), %xmm1       /* a = A[i] */
    movsd   (%rdx), %xmm2       /* p_i */
    movsd   (%rsi), %xmm5       /* s_i */

    /* s_i += a * r[j] */
    movsd   %xmm3, %xmm6        /* r[j] */
    mulsd   %xmm1, %xmm6        /* a * r[j] */
    addsd   %xmm6, %xmm5
    movsd   %xmm5, (%rsi)

    /* q_tail += a * p_i */
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm4

    /* Advance pointers */
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jnz     .Ltail_loop

.Lreduce:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    /* Add scalar tail contribution */
    addsd   %xmm4, %xmm0

    /* Store q[j] */
    movq    %r15, %rax
    movsd   %xmm0, (%rax,%r8,8)

    /* Advance row pointer by m*8 */
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %rax, %r9

    /* Increment j */
    incq    %r8
    jmp     .Lj_loop

.Ldone:
    /* Epilogue: restore callee-saved regs and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
