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
    # We'll use rsi for row count (n) and keep m in rdi
    movq %rsi, %rax             # rax = n (row count)
    movq %rdi, %r11             # r11 = m (for pointer arithmetic)
    andq $-4, %rdi              # rdi = vector count (m & ~3)
    movq %r11, %r10            # save m in r10 (not callee-saved in this context, but we'll restore r10 anyway)

.row_loop:
    # rax = row count, rdi = vector count, r10 = m, rdx = row pointer
    vxorps %ymm2, %ymm2, %ymm2  # clear vector accumulator
    vxorps %xmm8, %xmm8, %xmm8  # clear scalar accumulator
    vmovsd (%r10), %xmm3        # load r[i]  -- wait, r10 is now m, conflict!
    # Need to fix: we need r pointer. Use r10 for r pointer again, but we saved m in r10.
    # Better: keep m in r10 for pointer arithmetic, use r11 for vector count

    # Redo setup more carefully:
    # rdi = m (original), rsi = n (original), rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
    movq %rdi, %r12             # save m in r12 (but r12 is callee-saved!)
    # Can't use r12. Let's use r11 for m and recompute vector count each row.

    # Actually, let's just use the caller-saved registers more carefully:
    # rdi = m (original value, keep it), rsi = n (original, keep it)
    # rdx = A pointer (advances), rcx = s, r8 = q (advances), r9 = p
    # r10 = r pointer (advances), r11 = m (kept for pointer arithmetic)
    # rax = j, rbx = vector count (but rbx is callee-saved too!)
    # Use r11 for vector count, and recompute m each row from rdi.

    # Better plan: keep m in rdi, n in rsi, and use r11 as scratch.
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r

    xorl %eax, %eax             # j = 0
    movq %rdi, %r11             # r11 = m (original m)
    
.row_loop_start:
    # Check if we've processed all rows
    testq %rsi, %rsi
    jz .done
    
    vxorps %ymm2, %ymm2, %ymm2  # clear vector accumulator
    vxorps %xmm8, %xmm8, %xmm8  # clear scalar accumulator
    vmovsd (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3   # broadcast r[i]

    # vector count = m & ~3
    movq %r11, %rax
    andq $-4, %rax              # rax = vector count = m & ~3
    movq %rax, %rbx             # rbx = vector count (but rbx is callee-saved!)
    # Can't use rbx. Use rcx? But rcx is s pointer... 
    # Use r12? No, callee-saved.
    # Use r9? r9 is p pointer...
    
    # The real problem: we need several registers with only 6 caller-saved.
    # Available caller-saved: rdi, rsi, rdx, rcx, r8, r9, r10, r11, rax
    # That's actually 9 registers. We can use them all.
    
    # Let's just do it directly:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r, r11 = m
    # rax = j, and we'll use these
    
    movq %r11, %rax             # rax = m
    andq $-4, %rax              # rax = vector count (m & ~3)
    
    # Use rdx for A pointer (already), rdi for m (already), rsi for n (already)
    # For the vector loop, we need the vector count in some register.
    # Let's use r11 for vector count, but we need m later for scalar count.
    # We can recompute m from rdi if needed. So:
    
    movq %rax, %r11             # r11 = vector count
    xorl %eax, %eax             # j = 0
    testq %r11, %r11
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
    cmpq %r11, %rax
    jl .row_vector_loop
    
.row_scalar_tail:
    movq %rdi, %r11             # r11 = m
    cmpq %r11, %rax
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
    cmpq %r11, %rax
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
    leaq (%rdx,%rdi,8), %rdx    # row += m*8
    addq $8, %r10               # r++
    addq $8, %r8                # q++
    decq %rsi
    jmp .row_loop_start

.done:
    vzeroupper
    ret
.size bicg, .-bicg
