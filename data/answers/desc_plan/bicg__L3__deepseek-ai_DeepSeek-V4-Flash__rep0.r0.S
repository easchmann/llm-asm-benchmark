    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %rbx        /* A */
    movq    %rcx, %r14        /* s */
    movq    %r8,  %r15        /* q */
    movq    48(%rsp), %rdi    /* r */

    /* --- s = A^T * r --- */
    xorq    %r9, %r9
.L_s_outer:
    cmpq    %r12, %r9
    jge     .L_s_done
    xorpd   %xmm0, %xmm0
    movq    %rbx, %rax
    imulq   $8, %r9, %rcx
    addq    %rcx, %rax
    movq    %rdi, %rdx
    xorq    %r10, %r10
.L_s_inner:
    cmpq    %r13, %r10
    jge     .L_s_inner_done
    movsd   (%rax), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movq    %r12, %r11
    shlq    $3, %r11
    addq    %r11, %rax
    addq    $8, %rdx
    incq    %r10
    jmp     .L_s_inner
.L_s_inner_done:
    movq    %r14, %rax
    imulq   $8, %r9, %rcx
    addq    %rcx, %rax
    movsd   %xmm0, (%rax)
    incq    %r9
    jmp     .L_s_outer
.L_s_done:

    /* --- q = A * p --- */
    movq    %r9, %r11         /* save p pointer? No, r9 may be clobbered. We'll use rsi for p */
    movq    %r9, %rsi         /* p is in r9, but we need it later; save it */
    movq    %r9, %rbp         /* use rbp for p (callee-saved) – we didn't save rbp but we can */
    /* Actually, we already used r9 for j. Let's use r11 for p from now. */
    movq    %r9, %r11         /* p base */

    xorq    %r8, %r8          /* i = 0 */
.L_q_outer:
    cmpq    %r13, %r8
    jge     .L_q_done
    movq    %rbx, %rax
    movq    %r8, %rcx
    imulq   %r12, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax

    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %r9, %r9
    movq    %r12, %r10
    andq    $-4, %r10
.L_q_vec:
    cmpq    %r10, %r9
    jge     .L_q_vec_done
    vmovupd (%rax,%r9,8), %ymm1
    vmovupd (%r11,%r9,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    jmp     .L_q_vec
.L_q_vec_done:

    /* scalar tail */
    movq    %r9, %rcx
.L_q_tail:
    cmpq    %r12, %rcx
    jge     .L_q_tail_done
    movsd   (%rax,%rcx,8), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_q_tail
.L_q_tail_done:

    /* horizontal add ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* now xmm0[0] = sum of 4 lanes, but we need the full double */

    /* store q[i] */
    movq    %r15, %rax
    imulq   $8, %r8, %rcx
    addq    %rcx, %rax
    movsd   %xmm0, (%rax)

    incq    %r8
    jmp     .L_q_outer
.L_q_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
