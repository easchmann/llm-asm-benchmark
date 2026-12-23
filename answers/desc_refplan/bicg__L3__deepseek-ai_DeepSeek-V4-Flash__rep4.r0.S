    .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p
    # seventh arg r is at 8(%rsp)
    movq 8(%rsp), %r10          # r10 = r pointer

    # Save callee-saved registers we will use (if any) - none needed here
    # Plan uses only caller-saved: rdi, rsi, rdx, rcx, r8, r9, r10, rax, r11

    # --- Clear s[0..m-1] ---
    xorl %eax, %eax             # j = 0
    movq %rdi, %r11             # r11 = m
    andq $-4, %r11              # r11 = m & ~3 (vector count)
    testq %r11, %r11
    jz .clear_scalar_s
.clear_vector_s:
    vxorps %ymm0, %ymm0, %ymm0  # zero vector
.clear_vec_loop:
    vmovups %ymm0, (%rcx,%rax,8) # store 4 doubles (32 bytes)
    addq $4, %rax
    cmpq %r11, %rax
    jl .clear_vec_loop
.clear_scalar_s:
    cmpq %rdi, %rax
    jge .s_clear_done
.clear_scalar_loop:
    vmovsd $0.0, (%rcx,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .clear_scalar_loop
.s_clear_done:

    # --- Main loop over rows i=0..n-1 ---
    xorl %r11d, %r11d           # will hold m & ~3 again
    movq %rdi, %r11
    andq $-4, %r11              # r11 = vector count
    # rdx = current row pointer, rsi = remaining rows
    # We'll set up loop counter
    movq %rsi, %rax             # rax = n (row count)
    testq %rax, %rax
    jle .done                   # if n<=0 return

.row_loop:
    vxorps %ymm2, %ymm2, %ymm2  # clear accumulator for q[i]
    vmovsd (%r10), %xmm3        # load r[i]
    vbroadcastsd %xmm3, %ymm3   # broadcast r[i] to all lanes

    xorl %r9d, %r9d             # j = 0 (use r9d, but careful with p pointer)
    # save p pointer? We'll use r9 as loop counter, but p is in r9 originally.
    # We need p separately. Save p in a register not used otherwise:
    # Use r9 as counter is fine because we can reload p each iteration from r9+... but we already clobbered r9.
    # Fix: keep p in r9, use r12 (callee-saved) for counter? But we promised to use only caller-saved.
    # Alternative: use rax for row counter, and r9 for p pointer is fine, but we need a loop counter.
    # We'll use r11 as vector limit, and use r9d as j but with r9 as p base.
    # Actually we can use r9 as p base and use r11 as j? r11 holds vector count.
    # Let's restructure: use rbx? Must preserve. 
    # Since we promised caller-saved only, we can use rcx (s) but careful.
    # Better: use rax for n, rsi for n also original, so copy n to rbx? But rbx is callee-saved.
    # We are allowed to use any caller-saved registers. We have: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # We need: 
    #   rdi = m, rsi = n, rdx = A pointer advancing, rcx = s pointer, r8 = q pointer, r9 = p pointer, r10 = r pointer
    #   plus loop counters.
    # We can use r11 as vector count (j limit). Need j counter.
    # We can use rax as j, but rax is also row counter? Use rsi for n and decrement; but rsi also holds n? Actually we saved n in rsi.
    # We'll use r11 as m&~3, and use r9d as j, but r9 is p base.
    # Solution: copy p pointer to another register? Available caller-saved: rdi (m) is still needed for row stride; rsi (n) can be used as row counter.
    # Let's use:
    #   rax = current row pointer? Actually rdx is row pointer. We'll keep rdx as row pointer.
    #   rdi = m (to compute stride)
    #   rsi = remaining rows counter (initialize to n, decrement)
    #   rcx = s pointer
    #   r8  = q pointer
    #   r9  = p pointer (base, but we can use r11 as j loop counter)
    #   r10 = r pointer
    #   r11 = m&~3 (vector limit)
    #   rbx? no.
    # We can use rax as j counter, but then we need a row counter? rsi works.
    # Let's proceed:
    #   rsi = n (row count), will decrement.
    #   rax = j (column index)

    # Entry: rax = n (from earlier), but we need to preserve n? we set rax = n earlier, but now we can use rax as j.
    # We already have rax = n from test. Better to move n to rsi and use rax as j.
    movq %rsi, %rcx? No, rcx is s. Keep rsi = n (original), but we need row counter.
    # Let's reassign at start: 
    # At this point, after clearing s, we have rdi=m, rsi=n (unchanged), rdx=A, rcx=s, r8=q, r9=p, r10=r.
    # We'll use rsi as row counter, decrement each iteration.
    # r11 = m&~3

    # j loop:
    xorl %eax, %eax             # j = 0
    testq %r11, %r11
    jz .row_scalar_tail
.row_vector_loop:
    # load A[row][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4   # A[i][j..j+3]
    # ymm4 = A values
    # ymm2 += A * p[j..j+3]
    vmulpd (%r9,%rax,8), %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2
    # s[j..j+3] += A * r[i]  (r[i] broadcast in ymm3)
    vmulpd %ymm3, %ymm4, %ymm5
    # load s[j..j+3] and add
    vmovupd (%rcx,%rax,8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %r11, %rax
    jl .row_vector_loop
.row_scalar_tail:
    cmpq %rdi, %rax
    jge .row_reduce
.row_scalar_loop:
    # scalar: sum += A[i][j]*p[j]; s[j] += A[i][j]*r[i]
    vmovsd (%rdx,%rax,8), %xmm4   # A[i][j]
    vmovsd (%r9,%rax,8), %xmm5    # p[j]
    vmulsd %xmm4, %xmm5, %xmm5    # A*p
    vaddsd %xmm5, %xmm2, %xmm2    # add to accumulator (low lane)
    vmovsd (%rcx,%rax,8), %xmm6   # s[j]
    vmulsd %xmm4, %xmm3, %xmm7    # A * r[i] (xmm3 has r[i] broadcast in low lane)
    vaddsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rcx,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .row_scalar_loop
.row_reduce:
    # reduce ymm2 to scalar (horizontal sum)
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    # store to q[i]
    vmovsd %xmm2, (%r8)
    # advance
    leaq (%rdx,%rdi,8), %rdx    # row pointer += m*8
    addq $8, %r10               # r pointer += 8
    addq $8, %r8                # q pointer += 8
    decq %rsi                   # row count
    jnz .row_loop

.done:
    vzeroupper
    ret
.size bicg, .-bicg
