    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movsd   %xmm0, %xmm15
    movsd   %xmm1, %xmm14
    movq    %rdi, %r15

    movq    48(%rsp), %r10
    movq    56(%rsp), %r11
    movq    64(%rsp), %r12
    movq    72(%rsp), %r13

    movl    $1, %eax

    xorq    %rbx, %rbx
.L1_i:
    cmpq    %r15, %rbx
    jge     .L1_done
    movq    %rbx, %rdi
    imulq   %r15, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    vbroadcastsd (%rdx, %rbx, 8), %ymm3
    vbroadcastsd (%r8,  %rbx, 8), %ymm4
    xorq    %rax, %rax
.L1_vec:
    cmpq    $3, %r15
    jl      .L1_tail
    movq    %r15, %r14
    subq    $3, %r14
    cmpq    %r14, %rax
    jg      .L1_tail
    vmovupd (%rcx, %rax, 8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm5
    vmovupd (%r9,  %rax, 8), %ymm6
    vmulpd  %ymm6, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  (%rdi, %rax, 8), %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rax, 8)
    addq    $4, %rax
    jmp     .L1_vec
.L1_tail:
    cmpq    %r15, %rax
    jge     .L1_next
    movsd   (%rcx, %rax, 8), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   (%r9,  %rax, 8), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    addsd   (%rdi, %rax, 8), %xmm5
    movsd   %xmm5, (%rdi, %rax, 8)
    incq    %rax
    jmp     .L1_tail
.L1_next:
    incq    %rbx
    jmp     .L1_i
.L1_done:

    xorq    %rbx, %rbx
.L2_i:
    cmpq    %r15, %rbx
    jge     .L2_done
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.L2_j:
    cmpq    %r15, %rax
    jge     .L2_latch
    movq    %rax, %rdi
    imulq   %r15, %rdi
    addq    %rbx, %rdi
    movsd   (%rsi, %rdi, 8), %xmm1
    movsd   (%r12, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .L2_j
.L2_latch:
    mulsd   %xmm14, %xmm0
    addsd   (%r11, %rbx, 8), %xmm0
    movsd   %xmm0, (%r11, %rbx, 8)
    incq    %rbx
    jmp     .L2_i
.L2_done:

    xorq    %rbx, %rbx
    movq    %r15, %r14
    andq    $-4, %r14
.L3_vec:
    cmpq    %r14, %rbx
    jge     .L3_tail
    vmovupd (%r11, %rbx, 8), %ymm0
    vaddpd  (%r13, %rbx, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rbx, 8)
    addq    $4, %rbx
    jmp     .L3_vec
.L3_tail:
    cmpq    %r15, %rbx
    jge     .L3_done
    movsd   (%r11, %rbx, 8), %xmm0
    addsd   (%r13, %rbx, 8), %xmm0
    movsd   %xmm0, (%r11, %rbx, 8)
    incq    %rbx
    jmp     .L3_tail
.L3_done:

    xorq    %rbx, %rbx
.L4_i:
    cmpq    %r15, %rbx
    jge     .L4_done
    movq    %rbx, %rdi
    imulq   %r15, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    xorq    %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r15, %r14
    subq    $3, %r14
.L4_vec:
    cmpq    %r14, %rax
    jg      .L4_tail
    vmovupd (%rdi, %rax, 8), %ymm1
    vmovupd (%r11, %rax, 8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rax
    jmp     .L4_vec
.L4_tail:
    cmpq    %r15, %rax
    jge     .L4_hsum
    movsd   (%rdi, %rax, 8), %xmm1
    movsd   (%r11, %rax, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rax
    jmp     .L4_tail
.L4_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    mulsd   %xmm15, %xmm0
    addsd   (%r10, %rbx, 8), %xmm0
    movsd   %xmm0, (%r10, %rbx, 8)
    incq    %rbx
    jmp     .L4_i
.L4_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
