    .text
    .globl atax
    .type atax, @function
    .p2align 4
atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    movq    %rsi, %r13        # r13 = n
    leaq    (0), %r14         # temporary index
    salq    $3, %r14
    movq    %rsi, %r12
    imulq   %rsi, %rdx, %r12  # r12 = 8*n (row stride)

    # r11 = n & -4
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %r14d, %r14d
    .Lcyv:
    cmpq    %r11, %r14
    jge     .Lcys
    vmovups %ymm0, (%r8,%r14,8)
    addq    $4, %r14
    jmp     .Lcyv
    .Lcys:
    cmpq    %r13, %r14
    jge     .Lcyd
    vmovsd  %xmm0, (%r8,%r14,8)
    addq    $1, %r14
    jmp     .Lcys
    .Lcyd:

    # Outer loop: rdi counts down from m
    .Lout:
    cmpq    $0, %rdi
    jle     .Lend

    # Dot product: s = sum(A[i][j]*x[j])
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %r14d, %r14d
    .Ldv:
    cmpq    %r11, %r14
    jge     .Ldr
    vmovups (%rcx,%r14,8), %ymm1
    vmulps  (%rdx,%r14,8), %ymm1, %ymm1
    vaddps  %ymm1, %ymm0, %ymm0
    addq    $4, %r14
    jmp     .Ldv
    .Ldr:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    .Lds:
    cmpq    %r13, %r14
    jge     .Ldd
    vmulsd  (%rcx,%r14,8), %xmm0, %xmm0
    vaddsd  (%rdx,%r14,8), %xmm0, %xmm0
    addq    $1, %r14
    jmp     .Lds
    .Ldd:

    # Store to tmp
    movsd   %xmm0, (%r9)

    # Update y: y[j] += A[i][j]*s
    xorl    %r14d, %r14d
    .Luv:
    cmpq    %r11, %r14
    jge     .Lus
    vbroadcastsd (%r9), %ymm1
    vmovups (%rdx,%r14,8), %ymm2
    vmulps  %ymm1, %ymm2, %ymm2
    vaddps  (%r8,%r14,8), %ymm2, %ymm2
    vmovups %ymm2, (%r8,%r14,8)
    addq    $4, %r14
    jmp     .Luv
    .Lus:
    cmpq    %r13, %r14
    jge     .Lud
    vmulsd  (%rdx,%r14,8), %xmm0, %xmm2
    vaddsd  (%r8,%r14,8), %xmm2, %xmm2
    movsd   %xmm2, (%r8,%r14,8)
    addq    $1, %r14
    jmp     .Lus
    .Lud:

    # Advance
    addq    %r12, %rdx
    addq    $8, %r9
    decq    %rdi
    jmp     .Lout
    .Lend:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size atax, .-atax
