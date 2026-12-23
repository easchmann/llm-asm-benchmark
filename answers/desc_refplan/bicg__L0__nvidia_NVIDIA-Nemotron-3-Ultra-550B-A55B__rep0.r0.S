.section .text
.globl bicg
.type bicg, @function
bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # 7th argument r is at 8(%rsp)
    mov     r10, [rsp + 8]        # r10 = r (input vector)

    # r11 = m & -4 (vector loop limit)
    mov     r11, rdi
    and     r11, -4

    # ---------------------------------------------------------
    # Clear s[0..m-1] = 0.0
    # ---------------------------------------------------------
    vxorpd  ymm0, ymm0, ymm0      # ymm0 = 0
    xor     rax, rax              # j = 0

.clear_s_vec:
    cmp     rax, r11
    jge     .clear_s_sca
    vmovupd [rcx + rax*8], ymm0   # store 4 zeros
    add     rax, 4
    jmp     .clear_s_vec

.clear_s_sca:
    cmp     rax, rdi
    jge     .clear_done
    vmovsd  [rcx + rax*8], xmm0   # store 1 zero
    inc     rax
    jmp     .clear_s_sca

.clear_done:

    # ---------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    # ---------------------------------------------------------
    test    rsi, rsi
    jz      .done                 # n >= 1 per spec, but safe

.row_loop:
    # Broadcast r[i] to ymm3
    vbroadcastsd ymm3, [r10]      # ymm3 = {r[i], r[i], r[i], r[i]}

    # q accumulator
    vxorpd  ymm2, ymm2, ymm2      # ymm2 = 0

    # Vectorized column loop (j = 0; j < m_vec; j += 4)
    xor     rax, rax              # j = 0

.vec_loop:
    cmp     rax, r11
    jge     .vec_done

    vmovupd ymm4, [rdx + rax*8]       # load A[i][j..j+3]
    vmovupd ymm5, [r9 + rax*8]        # load p[j..j+3]

    # q[i] += A * p
    vmulpd  ymm5, ymm4, ymm5          # ymm5 = A * p
    vaddpd  ymm2, ymm2, ymm5          # accumulate in ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  ymm4, ymm4, ymm3          # ymm4 = A * r[i]
    vaddpd  ymm4, ymm4, [rcx + rax*8] # ymm4 += s[j..j+3]
    vmovupd [rcx + rax*8], ymm4       # store back to s

    add     rax, 4
    jmp     .vec_loop

.vec_done:
    # Reduce ymm2 (4 partial sums) to scalar in xmm2
    vextractf128 xmm4, ymm2, 1        # high 128 bits -> xmm4
    vaddpd  xmm2, xmm2, xmm4          # add low and high
    vpermilpd xmm4, xmm2, 1           # swap the two doubles
    vaddsd  xmm2, xmm2, xmm4          # xmm2 = sum of 4 elements

    # Scalar column loop (j = m_vec; j < m; j++)
.sca_loop:
    cmp     rax, rdi
    jge     .sca_done

    vmovsd  xmm4, [rdx + rax*8]       # a = A[i][j]
    vmovsd  xmm5, [r9 + rax*8]        # p[j]
    vmulsd  xmm5, xmm4, xmm5          # a * p[j]
    vaddsd  xmm2, xmm2, xmm5          # sum += a * p[j]

    vmulsd  xmm4, xmm4, xmm3          # a * r[i]  (xmm3 low = r[i])
    vaddsd  xmm4, xmm4, [rcx + rax*8] # + s[j]
    vmovsd  [rcx + rax*8], xmm4       # store s[j]

    inc     rax
    jmp     .sca_loop

.sca_done:
    # Store q[i]
    vmovsd  [r8], xmm2

    # Advance to next row
    lea     rdx, [rdx + rdi*8]        # A += 8*m (next row)
    add     r10, 8                    # r++
    add     r8, 8                     # q++

    dec     rsi
    jnz     .row_loop

.done:
    vzeroupper
    ret

.size bicg, .-bicg
