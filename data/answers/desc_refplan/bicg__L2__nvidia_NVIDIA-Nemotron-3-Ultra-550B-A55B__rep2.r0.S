.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load arguments
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th argument r at 8(%rsp)
    mov     r10, 8(%rsp)        # r10 = r

    # Compute m_rounded = m & -4
    mov     r11, rdi            # r11 = m
    and     r11, -4             # r11 = m & ~3

    # Clear s[0..m-1] = 0
    vxorpd  ymm0, ymm0, ymm0    # ymm0 = 0
    xor     rax, rax            # rax = 0
    test    r11, r11
    jz      .clear_scalar
.clear_vector:
    vmovupd [rcx + rax*8], ymm0
    add     rax, 4
    cmp     rax, r11
    jl      .clear_vector
.clear_scalar:
    cmp     rax, rdi
    jge     .clear_done
    vmovsd  [rcx + rax*8], xmm0
    inc     rax
    jmp     .clear_scalar
.clear_done:

    # Main loop over rows (n rows)
    test    rsi, rsi
    jz      .end
.row_loop:
    vxorpd  ymm2, ymm2, ymm2    # accumulator = 0
    vbroadcastsd ymm3, [r10]    # ymm3 = broadcast r[i]
    xor     rax, rax            # column index j = 0

    # Vectorized part (4 columns at a time)
    test    r11, r11
    jz      .scalar_part
.vector_loop:
    vmovupd ymm0, [rdx + rax*8]     # load A[i][j..j+3]
    vmovupd ymm1, [r9 + rax*8]      # load p[j..j+3]

    # Dot product: ymm2 += ymm0 * ymm1
    vmulpd  ymm4, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm4

    # s update: s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  ymm4, ymm0, ymm3
    vaddpd  ymm5, ymm4, [rcx + rax*8]
    vmovupd [rcx + rax*8], ymm5

    add     rax, 4
    cmp     rax, r11
    jl      .vector_loop

    # Reduce ymm2 (4 doubles) to scalar sum in xmm0
.scalar_part:
    vextractf128 xmm1, ymm2, 1      # high 128 bits
    vaddpd  xmm2, xmm2, xmm1        # add low and high
    vhaddpd xmm2, xmm2, xmm2        # horizontal add: xmm2[0] = sum of all 4
    vmovsd  xmm0, xmm2              # sum in xmm0

    # Scalar remainder loop
    cmp     rax, rdi
    jge     .store_q
.scalar_loop:
    vmovsd  xmm1, [rdx + rax*8]     # A[i][j]
    vmovsd  xmm2, [r9 + rax*8]      # p[j]
    vmovsd  xmm3, [r10]             # r[i] (scalar)

    vmulsd  xmm4, xmm1, xmm2        # A * p
    vaddsd  xmm0, xmm0, xmm4        # sum += A*p

    vmulsd  xmm4, xmm1, xmm3        # A * r[i]
    vaddsd  xmm4, xmm4, [rcx + rax*8] # s[j] + A*r[i]
    vmovsd  [rcx + rax*8], xmm4     # store s[j]

    inc     rax
    cmp     rax, rdi
    jl      .scalar_loop

    # Store q[i] = sum
.store_q:
    vmovsd  [r8], xmm0

    # Advance to next row
    add     r10, 8                  # r++
    add     r8, 8                   # q++
    lea     rdx, [rdx + rdi*8]      # A += m*8 (next row)
    dec     rsi
    jnz     .row_loop

.end:
    vzeroupper
    ret

.size bicg, .-bicg
