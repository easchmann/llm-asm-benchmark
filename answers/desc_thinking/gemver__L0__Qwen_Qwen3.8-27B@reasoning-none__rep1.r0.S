    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $40, %rsp

    movq    %rcx, %r14
    movq    %r11, %rcx
    movq    %r10, %r11
    movq    %r9,  %rbx
    movq    %r8,  %r15
    movq    %rdx, %r13
    movq    %rdi, %r12
    movq    16(%rbp), %rdx
    movq    24(%rbp), %r8
    movq    32(%rbp), %r9
    movq    %rdx, -8(%rbp)
    movq    %r8,  -16(%rbp)
    movq    %r9,  -24(%rbp)
    movq    %rcx, -32(%rbp)

    # STEP 1
    testq   %r12, %r12
    jle     .Ls2
    xorl    %eax, %eax
.Ls1_i:
    cmpq    %r12, %rax
    jge     .Ls2
    movsd   (%r14,%rax,8), %xmm6
    movsd   (%rbx,%rax,8), %xmm7
    xorl    %r10d, %r10d
.Ls1_j:
    cmpq    %r12, %r10
    jge     .Ls1_ni
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r10, %rcx
    lea     (%r13,%rcx,8), %rdx
    movsd   (%r15,%r10,8), %xmm2
    mulsd   %xmm6, %xmm2
    movsd   (%r11,%r10,8), %xmm3
    mulsd   %xmm7, %xmm3
    addsd   %xmm2, %xmm3
    addsd   (%rdx), %xmm3
    incq    %r10
    jmp     .Ls1_j
.Ls1_ni:
    incq    %rax
    jmp     .Ls1_i

.Ls2:
    # STEP 2
    testq   %r12, %r12
    jle     .Ls3
    xorl    %eax, %eax
.Ls2_i:
    cmpq    %r12, %rax
    jge     .Ls3
    xorpd   %xmm2, %xmm2
    xorl    %r10d, %r10d
.Ls2_j:
    cmpq    %r12, %r10
    jge     .Ls2_ni
    movq    %r10, %rcx
    imulq   %r12, %rcx
    addq    %rax, %rcx
    lea     (%r13,%rcx,8), %rdx
    movsd   (%rdx), %xmm3
    movq    -16(%rbp), %rsi
    movsd   (%rsi,%r10,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %r10
    jmp     .Ls2_j
.Ls2_ni:
    mulsd   %xmm1, %xmm2
    movq    -8(%rbp), %rsi
    addsd   (%rsi,%rax,8), %xmm2
    movsd   %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ls2_i

.Ls3:
    # STEP 3
    testq   %r12, %r12
    jle     .Ls4
    xorl    %eax, %eax
.Ls3_i:
    cmpq    %r12, %rax
    jge     .Ls4
    movq    -8(%rbp), %rsi
    movq    -24(%rbp), %rdi
    movsd   (%rsi,%rax,8), %xmm2
    movsd   (%rdi,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ls3_i

.Ls4:
    # STEP 4
    testq   %r12, %r12
    jle     .Lend
    xorl    %eax, %eax
.Ls4_i:
    cmpq    %r12, %rax
    jge     .Lend
    xorpd   %xmm2, %xmm2
    xorl    %r10d, %r10d
.Ls4_j:
    cmpq    %r12, %r10
    jge     .Ls4_ni
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r10, %rcx
    lea     (%r13,%rcx,8), %rdx
    movsd   (%rdx), %xmm3
    movq    -8(%rbp), %rsi
    movsd   (%rsi,%r10,8), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %r10
    jmp     .Ls4_j
.Ls4_ni:
    mulsd   %xmm0, %xmm2
    movq    -32(%rbp), %rsi
    addsd   (%rsi,%rax,8), %xmm2
    movsd   %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ls4_i

.Lend:
    addq    $40, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver
