.text
.globl mm3

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $16, %rsp

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %r10
    movq    104(%rsp), %r11
    movq    112(%rsp), %rcx
    movq    120(%rsp), %rdx
    movq    128(%rsp), %rsi
    movq    136(%rsp), %rdi
    movq    144(%rsp), %rax

    movq    %r14, -8(%rbp)

    xorq    %r8, %r8
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_done
    xorq    %r9, %r9
.L1_j:
    cmpq    %r13, %r9
    jge     .L1_next_i
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14
.L1_k:
    cmpq    -8(%rbp), %r14
    jge     .L1_k_done
    movq    %r8, %r15
    imulq   -8(%rbp), %r15
    addq    %r14, %r15
    shlq    $3, %r15
    movsd   (%r11, %r15, 1), %xmm1
    movq    %r14, %r15
    imulq   %r13, %r15
    addq    %r9, %r15
    shlq    $3, %r15
    movsd   (%rcx, %r15, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L1_k
.L1_k_done:
    movq    %r8, %r15
    imulq   %r13, %r15
    addq    %r9, %r15
    shlq    $3, %r15
    movsd   %xmm0, (%r10, %r15, 1)
    incq    %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r8
    jmp     .L1_i
.L1_done:

    xorq    %r8, %r8
.L2_i:
    cmpq    %r13, %r8
    jge     .L2_done
    xorq    %r9, %r9
.L2_j:
    cmpq    %r15, %r9
    jge     .L2_next_i
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14
.L2_k:
    cmpq    %rbx, %r14
    jge     .L2_k_done
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rsi, %rax, 1), %xmm1
    movq    %r14, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   (%rdi, %rax, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L2_k
.L2_k_done:
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%rdx, %rax, 1)
    incq    %r9
    jmp     .L2_j
.L2_next_i:
    incq    %r8
    jmp     .L2_i
.L2_done:

    xorq    %r8, %r8
.L3_i:
    cmpq    %r12, %r8
    jge     .L3_done
    xorq    %r9, %r9
.L3_j:
    cmpq    %r15, %r9
    jge     .L3_next_i
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14
.L3_k:
    cmpq    %r13, %r14
    jge     .L3_k_done
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    movsd   (%r10, %rax, 1), %xmm1
    movq    %r14, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   (%rdx, %rax, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L3_k
.L3_k_done:
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%rax, %rax, 1)
.L3_next_i:
    incq    %r8
    jmp     .L3_i
.L3_done:

    addq    $16, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
