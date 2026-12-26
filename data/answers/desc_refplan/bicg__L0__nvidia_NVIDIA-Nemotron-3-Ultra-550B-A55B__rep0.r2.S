.section .text
.globl bicg
.type bicg, @function
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th argument r is at 8(%rsp)
    movq    8(%rsp), %r10        # r10 = r (input vector)

    # r11 = m & -4 (vector loop limit)
    movq    %rdi, %r11
    andq    $-4, %r11

    # ---------------------------------------------------------
    # Clear s[0..m-1] = 0.0
    # ---------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = 0
    xorq    %rax, %rax           # j = 0

.clear_s_vec:
    cmpq    %r11, %rax
    jge     .clear_s_sca
    vmovupd %ymm0, (%rcx,%rax,8) # store 4 zeros
    addq    $4, %rax
    jmp     .clear_s_vec

.clear_s_sca:
    cmpq    %rdi, %rax
    jge     .clear_done
    vmovsd  %xmm0, (%rcx,%rax,8) # store 1 zero
    incq    %rax
    jmp     .clear_s_sca

.clear_done:

    # ---------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    # ---------------------------------------------------------
    testq   %rsi, %rsi
    jz      .done                # n >= 1 per spec, but safe

.row_loop:
    # Broadcast r[i] to ymm3
    vbroadcastsd (%r10), %ymm3   # ymm3 = {r[i], r[i], r[i], r[i]}

    # q accumulator
    vxorpd  %ymm2, %ymm2, %ymm2  # ymm2 = 0

    # Vectorized column loop (j = 0; j < m_vec; j += 4)
    xorq    %rax, %rax           # j = 0

.vec_loop:
    cmpq    %r11, %rax
    jge     .vec_done

    vmovupd (%rdx,%rax,8), %ymm4       # load A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5        # load p[j..j+3]

    # q[i] += A * p
    vmulpd  %ymm4, %ymm5, %ymm5        # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2        # accumulate in ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm4        # ymm4 = A * r[i]
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4 # ymm4 += s[j..j+3]
    vmovupd %ymm4, (%rcx,%rax,8)       # store back to s

    addq    $4, %rax
    jmp     .vec_loop

.vec_done:
    # Reduce ymm2 (4 partial sums) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4      # high 128 bits -> xmm4
    vaddpd  %xmm4, %xmm2, %xmm2        # add low and high
    vpermilpd $1, %xmm2, %xmm4         # swap the two doubles
    vaddsd  %xmm4, %xmm2, %xmm2        # xmm2 = sum of 4 elements

    # Scalar column loop (j = m_vec; j < m; j++)
.sca_loop:
    cmpq    %rdi, %rax
    jge     .sca_done

    vmovsd  (%rdx,%rax,8), %xmm4       # a = A[i][j]
    vmovsd  (%r9,%rax,8), %xmm5        # p[j]
    vmulsd  %xmm4, %xmm5, %xmm5        # a * p[j]
    vaddsd  %xmm5, %xmm2, %xmm2        # sum += a * p[j]

    vmulsd  %xmm3, %xmm4, %xmm4        # a * r[i]  (xmm3 low = r[i])
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4 # + s[j]
    vmovsd  %xmm4, (%rcx,%rax,8)       # store s[j]

    incq    %rax
    jmp     .sca_loop

.sca_done:
    # Store q[i]
    vmovsd  %xmm2, (%r8)

    # Advance to next row
    leaq    (%rdx,%rdi,8), %rdx        # A += 8*m (next row)
    addq    $8, %r10                   # r++
    addq    $8, %r8                    # q++

    decq    %rsi
    jnz     .row_loop

.done:
    vzeroupper
    ret

.size bicg, .-bicg
