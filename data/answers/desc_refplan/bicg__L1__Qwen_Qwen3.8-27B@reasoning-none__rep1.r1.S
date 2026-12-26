    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    movq    8(%rsp), %r10          # r10 = r

    # Precompute 8*m
    movq    %rdi, %r12
    salq    $3, %r12               # r12 = 8*m

    # r11 = m & -4
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s to zero
    # Vector part: 4 doubles at a time
    movq    $0, %rax
    cmpq    $0, %r11
    jle     .Lclear_s_done
.Lclear_s_loop:
    vpxor   %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lclear_s_loop
.Lclear_s_done:

    # Scalar tail for clearing s
    movq    %r11, %rax
    cmpq    %rdi, %rax
    jge     .Lclear_s_all_done
.Lclear_s_tail:
    vpxor   %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Lclear_s_tail
.Lclear_s_all_done:

    # Main loop over rows
    cmpq    $0, %rsi
    jle     .Lall_done

.Louter_loop:
    # Load r[i] and broadcast
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Clear ymm2 for dot product accumulation
    vpxor   %ymm2, %ymm2, %ymm2

    # Vector part: j from 0 to r11-1, step 4
    movq    $0, %rax
    cmpq    $0, %r11
    jle     .Lvec_done

.Linner_vec:
    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5
    # ymm2 += A * p
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # s[j..j+3] += A[i][j..j+3] * r[i]
    # Reload A into ymm6
    vmovupd (%rdx,%rax,8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    # Load current s
    vmovupd (%rcx,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Linner_vec
.Lvec_done:

    # Scalar tail: j from r11 to m-1
    movq    %r11, %rax
    cmpq    %rdi, %rax
    jge     .Lscalar_done

.Linner_scalar:
    # Load A[i][j]
    vmovsd  (%rdx,%rax,8), %xmm4
    # Load p[j]
    vmovsd  (%r9,%rax,8), %xmm5
    # sum += A * p
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # s[j] += A[i][j] * r[i]
    # Reload A into xmm6
    vmovsd  (%rdx,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    # Load current s[j]
    vmovsd  (%rcx,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax,8)

    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Linner_scalar
.Lscalar_done:

    # Reduce ymm2 to scalar sum
    # ymm2 = [a, b, c, d]
    # vpermilpd $0x11, %ymm2, %ymm5 -> [c, d, c, d]
    vpermilpd $0x11, %ymm2, %ymm5
    # Add low 128 bits: xmm2 = [a, b] + [c, d] = [a+c, b+d]
    vaddpd  %xmm5, %xmm2, %xmm2
    # Now xmm2 = [a+c, b+d, a+c, b+d]
    # Use vhaddpd to sum all
    vhaddpd %xmm2, %xmm2, %xmm2
    # xmm2[0] now has the total sum
    vmovsd  %xmm2, (%r8)

    # Advance pointers
    addq    %r12, %rdx            # rdx += 8*m
    addq    $8, %r10              # r10 += 8 (next r element)
    addq    $8, %r8               # r8 += 8 (next q element)
    decq    %rsi
    jnz     .Louter_loop

.Lall_done:
    vzeroupper
    ret
    .size bicg, .-bicg
