    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta
    movsd   %xmm0, -8(%rbp)     # alpha
    movsd   %xmm1, -16(%rbp)    # beta

    # Register assignment
    movq    %rdi, %r15          # n
    movq    %rsi, %r12          # A
    movq    %rdx, %r13          # u1
    movq    %rcx, %r14          # v1
    movq    %r8,  %rbx          # u2
    # r9 = v2
    movq    16(%rbp), %r10      # w
    movq    24(%rbp), %r11      # x

    # Phase 1
    xorl    %ecx, %ecx
.p1_i_loop:
    cmpq    %r15, %rcx
    jge     .p1_done
    movsd   (%r13,%rcx,8), %xmm0
    movsd   (%rbx,%rcx,8), %xmm1
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %rax
    xorl    %esi, %esi
.p1_j_loop:
    cmpq    %r15, %rsi
    jge     .p1_i_next
    movsd   (%r14,%rsi,8), %xmm2
    movsd   (%r9,%rsi,8), %xmm3
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   (%rax,%rsi,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rax,%rsi,8)
    incq    %rsi
    jmp     .p1_j_loop
.p1_i_next:
    incq    %rcx
    jmp     .p1_i_loop
.p1_done:

    # Phase 2
    movsd   -16(%rbp), %xmm1
    xorl    %ecx, %ecx
.p2_loop:
    cmpq    %r15, %rcx
    jge     .p2_done
    xorpd   %xmm2, %xmm2
    xorl    %edx, %edx
.p2_j_loop:
    cmpq    %r15, %rdx
    jge     .p2_j_done
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    movsd   (%r12,%rax,8), %xmm3
    movq    32(%rbp), %r8
    movsd   (%r8,%rdx,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %rdx
    jmp     .p2_j_loop
.p2_j_done:
    mulsd   %xmm1, %xmm2
    movsd   (%r11,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11,%rcx,8)
    incq    %rcx
    jmp     .p2_loop
.p2_done:

    # Phase 3
    xorl    %ecx, %ecx
.p3_loop:
    cmpq    %r15, %rcx
    jge     .p3_done
    movq    40(%rbp), %r8
    movsd   (%r8,%rcx,8), %xmm0
    movsd   (%r11,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rcx,8)
    incq    %rcx
    jmp     .p3_loop
.p3_done:

    # Phase 4
    movsd   -8(%rbp), %xmm1
    xorl    %ecx, %ecx
.p4_loop:
    cmpq    %r15, %rcx
    jge     .p4_done
    movq    %rcx, %rdx
    imulq   %r15, %rdx
    leaq    (%r12,%rdx,8), %rax
    xorpd   %xmm2, %xmm2
    xorl    %edx, %edx
.p4_j_loop:
    cmpq    %r15, %rdx
    jge     .p4_j_done
    movsd   (%rax,%rdx,8), %xmm3
    movsd   (%r11,%rdx,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %rdx
    jmp     .p4_j_loop
.p4_j_done:
    mulsd   %xmm1, %xmm2
    movsd   (%r10,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10,%rcx,8)
    incq    %rcx
    jmp     .p4_loop
.p4_done:

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
