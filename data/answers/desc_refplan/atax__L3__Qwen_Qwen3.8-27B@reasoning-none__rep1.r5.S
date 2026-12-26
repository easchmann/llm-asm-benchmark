    .text
    .globl atax
    .type atax, @function
    .p2align 4
atax:
    # Arguments (System V):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # r13 = n
    movq    %rsi, %r13

    # r12 = 8 * n (row stride in bytes)
    leaq    (%rsi,%rsi,7), %r12   # r12 = 8*n

    # r11 = n & -4 (largest multiple of 4 <= n)
    movq    %rsi, %r11
    andq    $-4, %r11

    # ------------------------------------------------------------------
    # Clear y[0..n-1] to zero
    # ------------------------------------------------------------------
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %r14d, %r14d
.Lcyv:
    cmpq    %r11, %r14
    jge     .Lcys
    vmovups %ymm0, (%r8,%r14,8)
    addq    $32, %r14
    jmp     .Lcyv
.Lcys:
    cmpq    %r13, %r14
    jge     .Lcyd
    vmovsd  %xmm0, (%r8,%r14,8)
    addq    $8, %r14
    jmp     .Lcys
.Lcyd:

    # ------------------------------------------------------------------
    # Outer loop over rows i = 0 .. m-1
    #   rdi counts down from m to 0
    #   rdx points to row i of A
    #   r9  points to tmp[i]
    # ------------------------------------------------------------------
.Lout:
    cmpq    $0, %rdi
    jle     .Lend

    # ----------------- Dot product: s = sum_j A[i][j] * x[j] --------
    vxorps  %ymm0, %ymm0, %ymm0
    xorl    %r14d, %r14d
.Ldv:
    cmpq    %r11, %r14
    jge     .Ldr
    vmovups (%rcx,%r14,8), %ymm1
    vmulps  (%rdx,%r14,8), %ymm1, %ymm1
    vaddps  %ymm1, %ymm0, %ymm0
    addq    $32, %r14
    jmp     .Ldv
.Ldr:
    # Reduce ymm0's four lanes into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
.Lds:
    cmpq    %r13, %r14
    jge     .Ldd
    vmulsd  (%rcx,%r14,8), %xmm0, %xmm0
    vaddsd  (%rdx,%r14,8), %xmm0, %xmm0
    addq    $8, %r14
    jmp     .Lds
.Ldd:

    # Store s into tmp[i]
    movsd   %xmm0, (%r9)

    # ----------------- Update y[j] += A[i][j] * s ------------------
    # Use xmm0 to hold s for scalar part; for vector part broadcast from tmp[i].
    xorl    %r14d, %r14d
.Luv:
    cmpq    %r11, %r14
    jge     .Lus
    vbroadcastsd (%r9), %ymm1
    vmovups (%rdx,%r14,8), %ymm2
    vmulps  %ymm1, %ymm2, %ymm2
    vaddps  (%r8,%r14,8), %ymm2, %ymm2
    vmovups %ymm2, (%r8,%r14,8)
    addq    $32, %r14
    jmp     .Luv
.Lus:
    # Reload s from tmp[i] into xmm0 (it may have been clobbered)
    movsd   (%r9), %xmm0
    cmpq    %r13, %r14
    jge     .Lud
    vmulsd  (%rdx,%r14,8), %xmm0, %xmm2
    vaddsd  (%r8,%r14,8), %xmm2, %xmm2
    movsd   %xmm2, (%r8,%r14,8)
    addq    $8, %r14
    jmp     .Lus
.Lud:

    # ----------------- Advance to next row --------------------------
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
