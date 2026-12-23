    .globl gemver
    .text
    .p2align 4
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # alpha in %rsi, beta in %rdx
    movq    %rsi, %xmm6
    movq    %rdx, %xmm7

    # A, u1, v1 in %rcx, %r8, %r9
    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %r9,  %r14
    movq    (%rsp), %r15    # u2
    movq    8(%rsp), %rbx   # v2

    movq    %rdi, %r10      # n

    # ---------- Phase 1: A = A + u1 v1^T + u2 v2^T ----------
    movq    $0, %r11
.L1_outer:
    cmpq    %r10, %r11
    jge     .L1_done

    leaq    (,%r11,8), %rax
    movsd   (%r13,%rax), %xmm0
    movsd   (%r15,%rax), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    movq    $0, %r8
    movq    %r11, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rax
    leaq    (%r12,%rax), %r9

.L1_inner:
    cmpq    %r10, %r8
    jge     .L1_tail
    cmpq    $4, %r8
    jae     .L1_tail

    leaq    (,%r8,8), %rax
    vmovupd (%r14,%rax), %ymm2
    vmovupd (%rbx,%rax), %ymm3
    vmovupd (%r9,%rax), %ymm4

    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4

    vmovupd %ymm4, (%r9,%rax)

    addq    $4, %r8
    jmp     .L1_inner

.L1_tail:
.L1_tail_loop:
    cmpq    %r10, %r8
    jge     .L1_next_i

    movsd   (%r14,%r8,8), %xmm2
    movsd   (%rbx,%r8,8), %xmm3
    movsd   (%r9,%r8,8), %xmm4

    movsd   (%r13,%r11,8), %xmm5
    movsd   (%r15,%r11,8), %xmm1

    mulsd   %xmm2, %xmm5
    mulsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm4
    movsd   %xmm4, (%r9,%r8,8)

    addq    $1, %r8
    jmp     .L1_tail_loop

.L1_next_i:
    addq    $1, %r11
    jmp     .L1_outer

.L1_done:

    # ---------- Phase 2: x = x + beta * A^T * y + z ----------
    movq    16(%rsp), %r15    # w
    movq    24(%rsp), %rbx    # x
    movq    32(%rsp), %r8     # y
    movq    40(%rsp), %r9     # z

    movq    $0, %rax
.L2_outer:
    cmpq    %r10, %rax
    jge     .L2_done

    movq    %r10, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jb      .L2_tail

    vzeroall %ymm0
    leaq    (,%rax,8), %rsi

    movq    $0, %rcx
.L2_inner:
    cmpq    %r10, %rcx
    jge     .L2_finish_vec

    movsd   (%r8,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %rcx, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx,%rsi), %rdx

    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $1, %rcx
    jmp     .L2_inner

.L2_finish_vec:
    vmovupd (%r9,%rsi), %ymm1
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%rsi), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx,%rsi)

    addq    $4, %rax
    jmp     .L2_outer

.L2_tail:
.L2_tail_loop:
    cmpq    %r10, %rax
    jge     .L2_done

    vzeroall %xmm0
    movq    $0, %rcx
.L2_tail_inner:
    cmpq    %r10, %rcx
    jge     .L2_tail_finish

    movsd   (%r8,%rcx,8), %xmm1

    movq    %rcx, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx,%rax,8), %rdx
    movsd   (%rdx), %xmm2

    vfmaddsd %xmm1, %xmm2, %xmm0

    addq    $1, %rcx
    jmp     .L2_tail_inner

.L2_tail_finish:
    leaq    (,%rax,8), %rdx
    movsd   (%r9,%rdx), %xmm1
    mulsd   %xmm7, %xmm0, %xmm0
    addsd   %xmm1, %xmm0, %xmm0
    movsd   (%rbx,%rdx), %xmm1
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rbx,%rdx)

    addq    $1, %rax
    jmp     .L2_tail

.L2_done:

    # ---------- Phase 3: w = w + alpha * A * x ----------
    movq    $0, %rax
.L3_outer:
    cmpq    %r10, %rax
    jge     .L3_done

    movq    %rax, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx), %rdx

    vzeroall %ymm0
    movq    $0, %rcx

.L3_inner:
    cmpq    %r10, %rcx
    jge     .L3_tail
    cmpq    $4, %rcx
    jae     .L3_tail

    leaq    (,%rcx,8), %rsi
    vmovupd (%rdx,%rsi), %ymm1
    vmovupd (%rbx,%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rcx
    jmp     .L3_inner

.L3_tail:
.L3_tail_loop:
    cmpq    %r10, %rcx
    jge     .L3_finish

    leaq    (,%rcx,8), %rsi
    movsd   (%rdx,%rsi), %xmm1
    movsd   (%rbx,%rsi), %xmm2
    vfmaddsd %xmm1, %xmm2, %xmm0

    addq    $1, %rcx
    jmp     .L3_tail_loop

.L3_finish:
    vextractf128 $1, %ymm0, %xmm1
    vmovlpd   %ymm0, %xmm0
    vhaddpd   %xmm0, %xmm1, %xmm0
    vhaddpd   %xmm0, %xmm0, %xmm0

    leaq    (,%rax,8), %rsi
    mulsd   %xmm6, %xmm0, %xmm0
    movsd   (%r15,%rsi), %xmm1
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r15,%rsi)

    addq    $1, %rax
    jmp     .L3_outer

.L3_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
