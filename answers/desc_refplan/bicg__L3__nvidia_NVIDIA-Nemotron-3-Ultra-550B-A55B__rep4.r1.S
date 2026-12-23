.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    movq    8(%rsp), %r10          # r10 = r

    # Compute vector loop limit: m & -4
    movq    %rdi, %r11             # r11 = m
    andq    $-4, %r11              # r11 = m & -4 (largest multiple of 4 <= m)

    # Clear s (size m) to zero because it is accumulation output
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xorl    %eax, %eax             # j = 0
.L_clear_s_vec:
    cmpq    %r11, %rax
    jge     .L_clear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)   # store 4 zeros to s[j]
    addq    $4, %rax
    jmp     .L_clear_s_vec
.L_clear_s_scalar:
    cmpq    %rdi, %rax             # compare with m
    jge     .L_clear_s_done
    movq    $0, (%rcx,%rax,8)      # store scalar zero
    incq    %rax
    jmp     .L_clear_s_scalar
.L_clear_s_done:

    # Main loop over n rows
    testq   %rsi, %rsi
    jz      .L_done_rows

.L_row_loop:
    # Clear accumulator for q[i] (dot product of row i with p)
    vxorpd  %ymm2, %ymm2, %ymm2    # ymm2 = 0
    # Broadcast r[i] to all lanes of ymm3
    vbroadcastsd (%r10), %ymm3     # ymm3 = {r[i], r[i], r[i], r[i]}

    # Vectorized column loop (step 4)
    xorl    %eax, %eax             # j = 0
.L_vec_loop:
    cmpq    %r11, %rax
    jge     .L_scalar_loop

    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5
    # ymm5 = A * p
    vmulpd  %ymm5, %ymm4, %ymm5
    # Accumulate into ymm2 (for q[i])
    vaddpd  %ymm5, %ymm2, %ymm2

    # ymm4 still holds A; compute A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm4
    # s[j..j+3] += A * r[i]  (load s, add, store)
    vmovupd (%rcx,%rax,8), %ymm5   # load s[j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5    # ymm5 = s + A*r[i]
    vmovupd %ymm5, (%rcx,%rax,8)   # store s[j..j+3]

    addq    $4, %rax
    jmp     .L_vec_loop

.L_scalar_loop:
    # Horizontal sum of ymm2 (4 doubles) -> low 64 bits of xmm2
    vextractf128 $1, %ymm2, %xmm3      # high 128 bits to xmm3
    vaddpd  %xmm3, %xmm2, %xmm2        # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2        # horizontal add: sum in xmm2[63:0]
    # Load scalar r[i] for tail
    vmovsd  (%r10), %xmm3              # xmm3 = r[i]

.L_scalar_loop_start:
    cmpq    %rdi, %rax
    jge     .L_store_q

    # Load A[i][j] and p[j]
    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    # sum += A * p
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # s[j] += A * r[i]
    vmovsd  (%rdx,%rax,8), %xmm4       # reload A[i][j]
    vmulsd  %xmm3, %xmm4, %xmm4        # xmm4 = A * r[i]
    vmovsd  (%rcx,%rax,8), %xmm5       # load s[j]
    vaddsd  %xmm4, %xmm5, %xmm5        # xmm5 = s[j] + A*r[i]
    vmovsd  %xmm5, (%rcx,%rax,8)       # store s[j]

    addq    $1, %rax
    jmp     .L_scalar_loop_start

.L_store_q:
    # Store accumulated dot product to q[i]
    vmovsd  %xmm2, (%r8)

    # Advance pointers to next row
    leaq    (%rdx,%rdi,8), %rdx        # A += m * 8 (row stride)
    addq    $8, %r10                   # r += 8
    addq    $8, %r8                    # q += 8

    decq    %rsi
    jnz     .L_row_loop

.L_done_rows:
    vzeroupper
    ret

.size bicg, .-bicg
