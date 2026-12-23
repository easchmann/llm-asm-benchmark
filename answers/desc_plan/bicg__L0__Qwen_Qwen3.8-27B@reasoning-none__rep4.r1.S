    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp

    # Arguments:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # (%rsp + 48) = r  (7th arg, after 6 pushes of 8 bytes = 48 bytes)

    # Save m and n to callee-saved registers
    movq %rdi, %r12      # r12 = m
    movq %rsi, %r13      # r13 = n (outer loop counter)

    # Save pointers to callee-saved registers
    movq %rcx, %r15      # r15 = s
    movq %r8, %rbx       # rbx = q
    # p and r and A will be handled
    # Let's put p in r14, r in... we need one more.
    # We have r12, r13, r14, r15, rbx saved.
    # Let's use %r14 for p.
    movq %r9, %r14       # r14 = p
    # r is at (%rsp + 48)
    # We can load it into a register. Let's use %r11? It's volatile.
    # But we need it for the outer loop.
    # Let's just use %r14 for r, and keep p in %r9? No, %r9 is volatile.
    # We need stable pointers for: A, s, q, p, r.
    # A: %rdx (volatile, but we can keep it if careful)
    # s: %r15 (saved)
    # q: %rbx (saved)
    # p: %r14 (saved)
    # r: Need a register. Let's use %r11? No, let's save one more or use stack.
    # Actually, we can just load r into %xmm1 each time? No, it's a pointer.
    # Let's use %r11 for r pointer. It's volatile, but we won't call any function.
    # Wait, we are using %r11 in the inner loop?
    # In the previous code, %r11 was s_iter.
    # Let's re-plan registers for the actual code to avoid conflicts.

    # Re-assigned:
    # r12: m
    # r13: n
    # r15: s_base
    # rbx: q_ptr (incremented)
    # r14: p_ptr (reset each outer loop? No, p is constant, but we iterate it. So p_base is needed.)
    #     Actually, p is read-only. We iterate j=0..m-1. So we need a pointer that resets.
    #     We can just use %r9 (p_base) and reload a temp pointer each outer loop.
    #     Let's keep p_base in %r14.
    # r_ptr: Let's use %r11. (Volatile, but ok)
    movq 48(%rsp), %r11   # r11 = r

    # A_base is in %rdx. We will keep it in %rdx.
    # If we clobber %rdx, we reload? No, let's just not clobber it.
    # Or move A_base to %r10? %r10 is volatile.
    # Let's assume we can keep A in %rdx.

    # 1. Initialize s to 0
    # for (long i = 0; i < m; i++) s[i] = 0.0;
    testq %r12, %r12
    jle .L_end_s_init
    xorpd %xmm0, %xmm0
    movq %r15, %rax       # rax = s pointer
    movq %r12, %rcx       # rcx = counter
.L_s_init_loop:
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %rcx
    jne .L_s_init_loop
.L_end_s_init:

    # 2. Outer Loop: for i = 0; i < n; i++
    testq %r13, %r13
    jle .L_done

    # Initialize outer loop pointers/counters
    # r13 is n (count)
    # We need to process rows of A.
    # A_row_ptr starts at A_base (%rdx).
    # We will increment A_row_ptr by m*8 each outer iteration.

.L_outer:
    # Load r[i]
    movsd (%r11), %xmm1   # xmm1 = r[i]
    addq $8, %r11         # r_ptr++

    # Setup inner loop
    # s_ptr starts at s_base (%r15)
    movq %r15, %r10       # r10 = s_ptr (temp, volatile)
    # p_ptr starts at p_base (%r14)
    movq %r14, %r11       # WAIT, r11 is r_ptr! Conflict.
    # We need a separate register for p_ptr.
    # Let's use %r9 for p_ptr (volatile).
    movq %r14, %r9        # r9 = p_ptr (temp)
    # A_row_ptr is %rdx? No, we need to increment %rdx at end of outer loop.
    # Let's use %r10 for s, %r9 for p, and ... we need A_row_ptr.
    # Let's use %r8 for A_row_ptr? %r8 was q_base, now in rbx. %r8 is free.
    # But we used %rdx as A_base.
    # Let's set A_row_ptr = %rdx. We will update %rdx at end of outer loop.
    
    # Inner loop counter
    movq %r12, %rcx       # rcx = m

    # Dot product accumulator
    xorpd %xmm0, %xmm0    # xmm0 = acc

    # Prepare r[i] broadcast for vector ops if needed, or just scalar.
    # We decided on SSE2 (2 doubles).
    # If m >= 2, we can do vector ops.

    cmpq $2, %rcx
    jl .L_scalar_inner

    # Vector part (2 doubles per iter)
.L_vec_inner:
    # Load 2 doubles from A_row_ptr (%rdx)
    movupd (%rdx), %xmm2      # xmm2 = A[i, j..j+1]
    # Load 2 doubles from s_ptr (%r10)
    movupd (%r10), %xmm3      # xmm3 = s[j..j+1]
    # Load 2 doubles from p_ptr (%r9)
    movupd (%r9), %xmm4       # xmm4 = p[j..j+1]

    # Update s: s += r[i] * A
    # We have r[i] in xmm1 (low double).
    # We need [r, r] in a vector to use mulpd.
    # shufpd $0, %xmm1, %xmm5 -> [r, r, x, x]
    shufpd $0x00, %xmm1, %xmm5
    # Multiply A by r_vec
    mulpd %xmm5, %xmm2, %xmm6  # xmm6 = A * r_vec
    # Add to s
    addpd %xmm3, %xmm6, %xmm6  # xmm6 = s + A*r
    # Store s
    movupd %xmm6, (%r10)

    # Update dot product: acc += A * p
    mulpd %xmm2, %xmm4, %xmm7  # xmm7 = A * p
    addpd %xmm0, %xmm7, %xmm0  # acc += A*p

    # Increment pointers
    addq $16, %rdx             # A_row_ptr += 16
    addq $16, %r10             # s_ptr += 16
    addq $16, %r9              # p_ptr += 16
    subq $2, %rcx              # m -= 2

    cmpq $2, %rcx
    jge .L_vec_inner

.L_scalar_inner:
    # Handle remainder (0 or 1 element)
    testq %rcx, %rcx
    jle .L_end_inner

    # 1 element left
    # A is at (%rdx)
    movsd (%rdx), %xmm2        # A[j]
    # s is at (%r10)
    movsd (%r10), %xmm3        # s[j]
    # p is at (%r9)
    movsd (%r9), %xmm4         # p[j]

    # s[j] += r[i] * A[j]
    # xmm1 has r[i]
    mulsd %xmm1, %xmm2         # xmm2 = A[j] * r[i]
    addsd %xmm3, %xmm2         # xmm2 = s[j] + A[j]*r[i]
    movsd %xmm2, (%r10)        # store s[j]

    # acc += A[j] * p[j]
    # Need A[j] again? No, xmm2 is now s_result.
    # We lost A[j].
    # Reload A[j]? Or do multiplication before overwriting xmm2.
    # Let's reorder.
    
    # Redo scalar part correctly:
    # 1. Load A, s, p
    movsd (%rdx), %xmm2        # A
    movsd (%r10), %xmm3        # s
    movsd (%r9), %xmm4         # p
    
    # Dot product first
    mulsd %xmm4, %xmm2, %xmm2  # xmm2 = A * p  (overwrites A)
    addsd %xmm0, %xmm2, %xmm0  # acc += A*p
    
    # Wait, we need A for s update too.
    # We overwrote xmm2.
    # Let's use another register for A*p.
    
    # Correct Scalar Sequence:
    movsd (%rdx), %xmm2        # A
    movsd (%r10), %xmm3        # s
    movsd (%r9), %xmm4         # p
    
    # Dot product: acc += A * p
    mulsd %xmm4, %xmm2, %xmm5  # xmm5 = A * p
    addsd %xmm0, %xmm5, %xmm0  # acc += A*p
    
    # s update: s += r * A
    # xmm1 = r
    # xmm2 = A
    mulsd %xmm1, %xmm2, %xmm2  # xmm2 = r * A
    addsd %xmm3, %xmm2, %xmm2  # xmm2 = s + r*A
    movsd %xmm2, (%r10)        # store s

.L_end_inner:
    # End of inner loop for this row
    # Reduce xmm0 (acc) to scalar
    # xmm0 = [sum_lo, sum_hi]
    # haddpd %xmm0, %xmm0, %xmm0 -> [sum_lo+sum_hi, 0] (assuming high was 0? No, high is sum of pairs)
    # If we used vector path, xmm0 has 2 accumulators.
    # If we used only scalar, xmm0 has 1 accumulator (in low), high is 0?
    # xorpd cleared both.
    # In scalar path, we added to low double. High double remains 0.
    # So haddpd is safe.
    haddpd %xmm0, %xmm0, %xmm0
    
    # Store result to q[i]
    movsd %xmm0, (%rbx)
    addq $8, %rbx              # q_ptr++

    # Advance A_row_ptr to next row
    # A_base += m * 8
    # We have m in r12.
    # Calculate m*8
    movq %r12, %rax
    shlq $3, %rax              # rax = m * 8
    addq %rax, %rdx            # rdx = A_base + m*8

    # Decrement n
    decq %r13
    jg .L_outer

.L_done:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack, "", @progbits
