    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    movq    48(%rsp), %rbx
    movq    56(%rsp), %r12
    movq    64(%rsp), %r13
    movq    72(%rsp), %r14
    movq    80(%rsp), %r15
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)

    # Phase 1
    xorq    %rax, %rax
.Lp1_i:
    cmpq    %rdi, %rax
    jge     .Lp1_done
    movq    %rdx, %r10
    imulq   %rax, %r10
    shlq    $3, %r10
    leaq    (%r12, %r10), %r10
    xorq    %r11, %r11
.Lp1_j:
    cmpq    %rsi, %r11
    jge     .Lp1_next_i
    movq    %rsi, %r12
    imulq   %rax, %r12
    addq    %r11, %r12
    shlq    $3, %r12
    leaq    (%rbx, %r12), %r12
    leaq    (%r13, %r11, 8), %r14
    xorpd   %xmm0, %xmm0
    movsd   -8(%rbp), %xmm1
    xorq    %r15, %r15
.Lp1_k:
    cmpq    %rdx, %r15
    jge     .Lp1_k_done
    movsd   (%r10), %xmm2
    addq    $8, %r10
    movsd   (%r14), %xmm3
    movq    %rsi, %r12
    shlq    $3, %r12
    addq    %r12, %r14
    mulsd   %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm0
    addq    $1, %r15
    jmp     .Lp1_k
.Lp1_k_done:
    movsd   %xmm0, (%r12)
    addq    $1, %r11
    jmp     .Lp1_j
.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i
.Lp1_done:
    # Phase 2
    xorq    %rax, %rax
.Lp2_i:
    cmpq    %rdi, %rax
    jge     .Lp2_done
    movq    %rsi, %r10
    imulq   %rax, %r10
    shlq    $3, %r10
    leaq    (%rbx, %r10), %r10
    xorq    %r11, %r11
.Lp2_j:
    cmpq    %rcx, %r11
    jge     .Lp2_next_i
    movq    %rcx, %r12
    imulq   %rax, %r12
    addq    %r11, %r12
    shlq    $3, %r12
    leaq    (%r15, %r12), %r12
    movsd   (%r12), %xmm0
    movsd   -16(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    xorq    %r13, %r13
.Lp2_k:
    cmpq    %rsi, %r13
    jge     .Lp2_k_done
    movsd   (%r10, %r13, 8), %xmm2
    movq    %rcx, %r14
    imulq   %r13, %r14
    addq    %r11, %r14
    shlq    $3, %r14
    leaq    (%r14, %r14, 0), %r14
    movsd   0(%r14), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    addq    $1, %r13
    jmp     .Lp2_k
.Lp2_k_done:
    movsd   %xmm0, (%r12)
    addq    $1, %r11
    jmp     .Lp2_j
.Lp2_next_i:
    addq    $1, %rax
    jmp     .Lp2_i
.Lp2_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
