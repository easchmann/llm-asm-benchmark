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
    pushq   %r11
    movq    %rsp, %rbp
    subq    $48, %rsp

    movq    96(%rbp), %r12
    movq    104(%rbp), %r13
    movq    112(%rbp), %r14
    movq    120(%rbp), %r15

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movq    %rdi, 16(%rsp)
    movq    %rsi, 24(%rsp)
    movq    %rdx, 32(%rsp)
    movq    %rcx, 40(%rsp)
    movq    %r8,  48(%rsp)
    movq    %r9,  56(%rsp)

    movq    16(%rsp), %r12
    movq    24(%rsp), %r13
    movq    32(%rsp), %r14
    movq    40(%rsp), %r15
    movq    48(%rsp), %rbx
    movq    56(%rsp), %r11

    testq   %r12, %r12
    je      .L_end

    xorl    %eax, %eax
.L_s1_i:
    cmpq    %rax, %r12
    jge     .L_s1_done
    movsd   (%r14,%rax,8), %xmm0
    movsd   (%rbx,%rax,8), %xmm1
    movq    %rax, %rdi
    mulq    %r12
    salq    $3, %rdi
    leaq    (%r13,%rdi), %rdi
    xorl    %ecx, %ecx
.L_s1_j:
    cmpq    %rcx, %r12
    jge     .L_s1_jd
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r11,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%rdi,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_s1_j
.L_s1_jd:
    incq    %rax
    jmp     .L_s1_i
.L_s1_done:
    nop

.L_end:
    addq    $48, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
