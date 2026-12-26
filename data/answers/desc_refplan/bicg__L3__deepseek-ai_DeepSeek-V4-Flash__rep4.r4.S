    .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
    # seventh arg r is at 8(%rsp)
    movq 8(%rsp), %r10          # r10 = r pointer

    # --- Clear s[0..m-1] ---
    xorl %eax, %eax             # j = 0
    movq %rdi, %r11
    andq $-4, %r11              # r11 = m & ~3
    testq %r11, %r11
    jz .clear_scalar_s
    vxorps %ymm0, %ymm0, %ymm0
.clear_vec_loop:
    vmovups %ymm0, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %r11, %rax
    jl .clear_vec_loop
.clear_scalar_s:
    cmpq %rdi, %rax
    jge .s_clear_done
.clear_scalar_loop:
    vmovsd %xmm0, (%rcx,%rax,8)  # store 0.0 (xmm0 is zero)
    incq %rax
    cmpq %rdi, %rax
    jl .clear_scalar_loop
.s_clear_done:

    # --- Main loop over rows ---
    movq %rsi, %r11             # keep n in r11 (row count)  -- use r11 since rsi may be clobbered
    movq %rdi, %r12             # keep m in r12 for later use
    andq $-4, %r11              # r11 = vector count (m & ~3) -- reuse but careful: we need n later
    # Actually, we overwrote r11. Fix: use r13 for vector count.
    movq %rdi, %r13
    andq $-4, %r13              # r13 = vector count (m & ~3)

.row_loop:
    # rsi = remaining rows? No! rsi is n; we use r12 for m, r13 for vector count
    vxorps %ymm2, %ymm2, %ymm2  # clear vector accumulator
    vxorps %xmm8, %xmm8, %xmm8  # clear scalar accumulator
    vmovsd (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3   # broadcast r[i]

    xorl %eax, %eax             # j = 0
    testq %r13, %r13
    jz .row_scalar_tail
.row_vector_loop:
    vmovupd (%rdx,%rax,8), %ymm4   # A[i][j..j+3]
    vmulpd (%r9,%rax,8), %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    vmulpd %ymm3, %ymm4, %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %r13, %rax
    jl .row_vector_loop
.row_scalar_tail:
    cmpq %r12, %rax
    jge .row_reduce
.row_scalar_loop:
    vmovsd (%rdx,%rax,8), %xmm4   # A[i][j]
    vmovsd (%r9,%rax,8), %xmm5    # p[j]
    vmulsd %xmm4, %xmm5, %xmm5    # A*p
    vaddsd %xmm5, %xmm8, %xmm8    # add to scalar accumulator
    vmovsd (%rcx,%rax,8), %xmm6   # s[j]
    vmulsd %xmm4, %xmm3, %xmm7    # A * r[i]
    vaddsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rcx,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jl .row_scalar_loop
.row_reduce:
    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm0  # extract upper 128 bits
    vaddpd %xmm0, %xmm2, %xmm2     # add to lower 128 bits
    vhaddpd %xmm2, %xmm2, %xmm2    # horizontal sum of lower 128 bits
    # Add scalar accumulator to result
    vaddsd %xmm8, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)            # store q[i]

    # advance pointers
    leaq (%rdx,%r12,8), %rdx    # row += m*8
    addq $8, %r10               # r++
    addq $8, %r8                # q++
    decq %rsi
    jnz .row_loop

.done:
    vzeroupper
    ret
.size bicg, .-bicg
