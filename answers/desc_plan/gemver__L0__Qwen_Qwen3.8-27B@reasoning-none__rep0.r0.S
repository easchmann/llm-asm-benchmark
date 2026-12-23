    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $8, %rsp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp
    # Locals: -8=alpha, -16=beta, -24=w, -32=x, -40=y, -48=stride
    
    movq    %rsi, -8(%rbp)
    movq    %rdx, -16(%rbp)
    movq    %rcx, %rbx
    movq    %r8,  %r12
    movq    %r9,  %r13
    movq    56(%rbp), %r14
    movq    64(%rbp), %r15
    movq    72(%rbp), -24(%rbp)
    movq    80(%rbp), -32(%rbp)
    movq    88(%rbp), -40(%rbp)
    movq    96(%rbp), %r8
    imulq   $8, %rdi, %r10
    movq    %r10, -48(%rbp)

    # BLOCK 1
    xorl    %esi, %esi
.b1_i:
    cmpq    %esi, %rdi
    je      .b2_start
    movsd   (%r12,%rsi,8), %xmm0
    movsd   (%r14,%rsi,8), %xmm1
    movq    %rsi, %r11
    imulq   %r11, %r10, %r11
    leaq    (%rbx,%r11), %r11
    xorl    %ecx, %ecx
.b1_j:
    cmpq    %rcx, %rdi
    je      .b1_next
    movsd   (%r13,%rcx,8), %xmm2
    movsd   (%r15,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .b1_j
.b1_next:
    incq    %esi
    jmp     .b1_i

    # BLOCK 2
.b2_start:
    movq    -32(%rbp), %rcx
    movq    -40(%rbp), %rdx
    xorl    %esi, %esi
.b2_i:
    cmpq    %esi, %rdi
    je      .b3_start
    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.b2_j:
    cmpq    %rcx, %rdi
    je      .b2_next
    movq    %rcx, %r11
    imulq   %r11, %r10, %r11
    leaq    (%rbx,%r11,%rsi,8), %r11
    movsd   (%r11), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .b2_j
.b2_next:
    mulsd   -16(%rbp), %xmm0
    addsd   %xmm0, (%rcx,%rsi,8)
    incq    %esi
    jmp     .b2_i

    # BLOCK 3
.b3_start:
    movq    -32(%rbp), %rcx
    xorl    %esi, %esi
.b3_i:
    cmpq    %esi, %rdi
    je      .b4_start
    addsd   (%r8,%rsi,8), (%rcx,%rsi,8)
    incq    %esi
    jmp     .b3_i

    # BLOCK 4
.b4_start:
    movq    -24(%rbp), %rax
    movq    -32(%rbp), %rdx   # save x in rdx
    xorl    %esi, %esi
.b4_i:
    cmpq    %esi, %rdi
    je      .done
    xorpd   %xmm0, %xmm0
    movq    %rsi, %r11
    imulq   %r11, %r10, %r11
    leaq    (%rbx,%r11), %r11
    xorl    %ecx, %ecx
.b4_j:
    cmpq    %rcx, %rdi
    je      .b4_next
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .b4_j
.b4_next:
    mulsd   -8(%rbp), %xmm0
    addsd   %xmm0, (%rax,%rsi,8)
    incq    %esi
    jmp     .b4_i

.done:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    addq    $8, %rsp
    popq    %rbp
    ret
    .size gemver, .-gemver
