    .text
    .globl atax
    .type atax, @function
    .p2align 4
atx:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    movq  %rsi, %r13        # r13 = n
    movq  %rsi, %r10
    salq  $3, %r10          # r10 = 8*n (row stride)
    movq  %rsi, %r11
    andq  $-4, %r11         # r11 = n & -4

    # Clear y
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %r14, %r14
    .Lcyv:
    cmpq    %r11, %r14
    jge     .Lcys
    vmovups %ymm0, (%r8,%r14,8)
    addq    $4, %r14
    jmp     .Lcyv
    .Lcys:
    cmpq    %r13, %r14
    jge     .Lcyd
    movsd   %xmm0, (%r8,%r14,8)
    addq    $1, %r14
    jmp     .Lcys
    .Lcyd:

    # Outer loop: rdi counts down from m
    .Lout:
    cmpq    $0, %rdi
    jle     .Lend

    # Dot product: s = sum(A[i][j]*x[j])
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %r14, %r14
    .Ldv:
    cmpq    %r11, %r14
    jge     .Ldr
    vmovups (%rcx,%r14,8), %ymm1
    vmulps  (%rdx,%r14,8), %ymm1, %ymm1
    vaddps  %ymm1, %ymm0, %ymm0
    addq    $4, %r14
    jmp     .Ldv
    .Ldr:
    vextractf128 $1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $0, %ymm0, %ymm0
    vshufpd $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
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
    xorl    %r14, %r14
    .Luv:
    cmpq    %r11, %r14
    jge     .Lus
    vbroadcastsd (%r9), %ymm1
    vmovups (%rdx,%r14,8), %ymm2
    vmulps  %ymm1, %ymm2, %ymm2
    vaddps  %ymm2, (%r8,%r14,8), %ymm2
    vmovups %ymm2, (%r8,%r14,8)
    addq    $4, %r14
    jmp     .Luv
    .Lus:
    cmpq    %r13, %r14
    jge     .Lud
    vmulsd  (%rdx,%r14,8), %xmm0, %xmm2
    vaddsd  %xmm2, (%r8,%r14,8), %xmm2
    movsd   %xmm2, (%r8,%r14,8)
    addq    $1, %r14
    jmp     .Lus
    .Lud:

    # Advance
    addq    %r10, %rdx
    addq    $8, %r9
    decq    %rdi
    jmp     .Lout
    .Lend:
    vzeroupper
    ret
    .size atax, .-atx
