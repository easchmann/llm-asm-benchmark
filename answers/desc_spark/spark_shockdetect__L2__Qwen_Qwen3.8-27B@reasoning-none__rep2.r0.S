    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=n, rsi=q, xmm2=tiny, rdx=shock
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # q
    movsd   %xmm2, %xmm12       # tiny
    movq    %rdx, %r14          # shock

    cmpq    $0, %r12
    jle     .done

    xorl    %ebp, %ebp          # i = 0
.loop:
    cmpq    %r12, %rbp
    jge     .done

    # i = rbp
    # Compute 56*i
    movq    %rbp, %r15
    imulq   $56, %r15

    # Cell i-1 base: q + 56*i
    leaq    (%r13, %r15), %r15      # r15 = &cell_{i-1}
    # Cell i base: q + 56*i + 56
    leaq    56(%r13, %r15), %r11    # r11 = &cell_i
    # Cell i+1 base: q + 56*i + 112
    leaq    112(%r13, %r15), %r10   # r10 = &cell_{i+1}

    # Load cell i-1: density(0), x-vel(8), pressure(32), gamma(40)
    movsd   (%r15), %xmm0
    movsd   8(%r15), %xmm1
    movsd   32(%r15), %xmm2
    movsd   40(%r15), %xmm3

    # Load cell i: density(0), x-vel(8), pressure(32), gamma(40)
    movsd   (%r11), %xmm4
    movsd   8(%r11), %xmm5
    movsd   32(%r11), %xmm6
    movsd   40(%r11), %xmm7

    # Load cell i+1: density(0), x-vel(8), pressure(32), gamma(40)
    movsd   (%r10), %xmm8
    movsd   8(%r10), %xmm9
    movsd   32(%r10), %xmm10
    movsd   40(%r10), %xmm11

    # Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    maxsd   %xmm12, %xmm0
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3          # c_{i-1} in xmm3

    # Compute c_i
    maxsd   %xmm12, %xmm4
    mulsd   %xmm6, %xmm7
    divsd   %xmm4, %xmm7
    sqrtsd  %xmm7, %xmm7          # c_i in xmm7

    # Compute c_{i+1}
    maxsd   %xmm12, %xmm8
    mulsd   %xmm10, %xmm11
    divsd   %xmm8, %xmm11
    sqrtsd  %xmm11, %xmm11        # c_{i+1} in xmm11

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd   %xmm7, %xmm3
    minsd   %xmm11, %xmm3         # c_min in xmm3

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    # p_{i-1} in xmm2, p_i in xmm6, p_{i+1} in xmm10
    minsd   %xmm6, %xmm2
    minsd   %xmm10, %xmm2         # p_min in xmm2

    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    # u_{i+1} in xmm9, u_{i-1} in xmm1
    subsd   %xmm1, %xmm9          # xmm9 = u_{i+1} - u_{i-1}

    # G_i = |0.5 * (p_{i+1} - p_{i-1})|
    # Condition 1: G_i >= 0.5 * p_min  <=>  |p_{i+1} - p_{i-1}| >= p_min
    # p_{i+1} in xmm10, p_{i-1} in xmm2 (but xmm2 is now p_min!)
    
    # Oops, I need p_{i-1} again. Let me reload it.
    movsd   32(%r15), %xmm13      # p_{i-1} again in xmm13
    
    subsd   %xmm13, %xmm10        # xmm10 = p_{i+1} - p_{i-1}
    
    # Check |xmm10| >= xmm2 (p_min)
    # i.e., xmm10 >= xmm2 or xmm10 <= -xmm2
    
    cmpsd   %xmm2, %xmm10
    jae     .cond1_ok
    
    # Check xmm10 <= -p_min
    movapd  %xmm2, %xmm13
    xorpd   %xmm13, %xmm13
    subsd   %xmm2, %xmm13         # xmm13 = -p_min
    cmpsd   %xmm13, %xmm10
    jbe     .cond1_ok
    
    # Condition 1 fails
    xorl    %esi, %esi            # shock[i] = 0
    jmp     .store

.cond1_ok:
    # Condition 2: D_i <= -0.1 * c_min
    # D_i = 0.5 * (u_{i+1} - u_{i-1}) = 0.5 * xmm9
    # Threshold = -0.1 * c_min = -0.1 * xmm3
    
    # 0.5 * xmm9 <= -0.1 * xmm3
    # <=> 5 * xmm9 <= -xmm3  (multiply both sides by 10)
    
    # Negate c_min:
    movapd  %xmm3, %xmm13
    xorpd   %xmm13, %xmm13
    subsd   %xmm3, %xmm13         # xmm13 = -c_min
    
    # Compute 5 * (u_{i+1} - u_{i-1}):
    # Load 5.0 and multiply
    mulsd   .Lfive(%rip), %xmm9   # xmm9 = 5 * (u_{i+1} - u_{i-1})
    
    cmpsd   %xmm13, %xmm9
    jbe     .cond2_ok
    
    # Condition 2 fails
    xorl    %esi, %esi            # shock[i] = 0
    jmp     .store

.cond2_ok:
    movl    $1, %esi              # shock[i] = 1

.store:
    movq    %rsi, (%r14, %rbp, 8)  # shock[i] = rsi (0 or 1)
    
    incq    %rbp
    jmp     .loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lfive:  .quad 0x4014000000000000  # 5.0
