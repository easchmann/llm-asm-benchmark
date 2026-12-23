    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes, the incoming stack arg r is at 56(%rsp)
    movq    56(%rsp), %rbx      # rbx = r
    movq    %rdi, %rbp          # rbp = m
    movq    %rsi, %r12          # r12 = n
    movq    %rdx, %r13          # r13 = A

    # Zero out s[0..m-1]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
zero_loop:
    cmpq    %rbp, %rax
    jge     zero_done
    movq    %rbp, %r14
    subq    %rax, %r14
    cmpq    $4, %r14
    jb      zero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     zero_loop
zero_tail:
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     zero_loop
zero_done:

    # Main loop: for each row i, compute q[i] and accumulate into s
    xorl    %r14d, %r14d
outer_loop:
    cmpq    %r12, %r14
    jge     outer_done

    vmovsd  (%rbx,%r14,8), %xmm15
    vxorpd  %xmm14, %xmm14, %xmm14

    movq    %r14, %rdx
    imulq   %rbp, %rdx
    leaq    (%r13,%rdx,8), %rdx

    xorl    %eax, %eax
inner_loop:
    cmpq    %rbp, %rax
    jge     inner_done

    vmovsd  (%rdx,%rax,8), %xmm0
    vmovsd  (%r9,%rax,8),  %xmm1
    vmulsd  %xmm0, %xmm15, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    vmulsd  %xmm0, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm14, %xmm14
    incq    %rax
    jmp     inner_loop
inner_done:
    vmovsd  %xmm14, (%r8,%r14,8)
    incq    %r14
    jmp     outer_loop
outer_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   bicg, .-bicg
