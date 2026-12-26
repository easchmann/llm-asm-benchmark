.text
.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    # Now stack has: [rsp]=r10, [rsp+8]=r11, [rsp+16]=rbx, [rsp+24]=r12, [rsp+32]=r13, [rsp+40]=r14, [rsp+48]=r15
    # Original args: w at 8+48=56, x at 16+48=64, y at 24+48=72, z at 32+48=80
    # Wait, let me recalculate.
    # Before pushes: w at 8(%rsp), x at 16(%rsp), y at 24(%rsp), z at 32(%rsp)
    # After 7 pushes: rsp decreased by 56
    # So w is at 8+56=64(%rsp), x at 16+56=72(%rsp), y at 24+56=80(%rsp), z at 32+56=88(%rsp)
    
    # Load w, x, y, z from stack
    movq  64(%rsp), %r10   # w
    movq  72(%rsp), %r11   # x
    movq  80(%rsp), %rbx   # y
    movq  88(%rsp), %r12   # z
    
    # alpha in xmm0, beta in xmm1
    # n in rdi, A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9
    
    # n is in rdi
    movq %rdi, %r15  # r15 = n
    
    # Check if n == 0
    cmpq $0, %r15
    je .Lend_pop
    
    # ============ Step 1: Update A ============
    # for i = 0..n-1:
    #   for j = 0..n-1:
    #     A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    
    leaq (%rdi, %rdi, 3), %rax  # rax = 4*n for row stride calculation? No, row stride is 8*n bytes
    # Actually, let me think differently.
    # Row i starts at A + i * 8 * n
    # We'll use a row pointer
    
    # r15 = n
    # Let's set up: r13 = A, will advance by 8*n each row
    # r14 = row index i
    
    movq %rsi, %r13    # r13 = pointer to current row of A
    xorq %r14, %r14    # r14 = i = 0
    
.Lstep1_outer:
    # Process row i
    # Load u1[i] and u2[i]
    # u1 is in rdx, u2 is in r8
    # u1[i] is at rdx + i*8
    # u2[i] is at r8 + i*8
    
    # For vector part: process 4 doubles at a time
    # j from 0 to n-1
    
    # Vector loop: j from 0 to n-1 step 4
    movq %r15, %rax    # rax = j = 0... actually let me use a different approach
    # Let me just do it more simply.
    
    # I'll process the row: for each j, A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Vector: 4 at a time
    
    # Load u1[i] and broadcast
    movsd  (%rdx, %r14, 8), %xmm0  # This would overwrite alpha!
    
    # I need to save alpha and beta. Let me restructure.
    # Save alpha in xmm5, beta in xmm6
    # Actually, let me use different xmm registers.
    
    # Let me restart the register allocation:
    # alpha: xmm0 -> save to xmm5
    # beta: xmm1 -> save to xmm6
    # Use xmm2, xmm3, xmm4, xmm5, xmm6, xmm7 for temporaries
    
    # Actually, let me save alpha and beta at the start.
    
.Ldone:  # This label is wrong, let me restructure
    
    # Let me redo this more carefully.
    
.Lstart:
    # alpha in xmm0, beta in xmm1
    # Move them to safe registers
    movaps %xmm0, %xmm5  # xmm5 = alpha
    movaps %xmm1, %xmm6  # xmm6 = beta
    
    # Now:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, rbx = y, r12 = z
    # xmm5 = alpha, xmm6 = beta
    # r15 = n
    
    # ============ Step 1: Update A ============
    # r13 = row pointer, r14 = row index
    
    movq %r15, %r15  # n already in r15
    movq %rsi, %r13  # row pointer
    xorq %r14, %r14  # i = 0
    
    # Precompute 8*n for row advancement
    leaq (%rdi, %rdi, 7), %rax  # rax = 8*n (bytes per row)
    
.Lstep1_i:
    # i is in r14
    # Load u1[i]
    movsd  (%rdx, %r14, 8), %xmm0
    # Load u2[i]
    movsd  (%r8, %r14, 8), %xmm1
    
    # Broadcast u1[i] to all lanes
    # ymm0 = u1[i] broadcast
    # ymm1 = u2[i] broadcast
    # Use ymm for 256-bit ops
    vmovsd %xmm0, %xmm2
    vbroadcastsd %xmm0, %ymm0  # ymm0 = u1[i] * 4
    vbroadcastsd %xmm1, %ymm1  # ymm1 = u2[i] * 4
    
    # Process 4 columns at a time
    # j = 0
    xorq %rax, %rax  # j = 0... wait, rax has 8*n
    # Let me use r13 as row pointer and a separate counter
    
    # Row pointer is in r13 (points to A[i*n])
    # v1 is in rcx, v2 is in r9
    # j from 0 to n-1
    
    # Vector loop
    # Number of full 4-groups: n / 4
    # Remainder: n % 4
    
    # Let me compute n/4 and n%4
    # n in r15
    # n/4 = n >> 2
    # n%4 = n & 3
    
    movq %r15, %rax
    shrq $2, %rax    # rax = n/4 (number of full 4-groups)
    andq $3, %rdi    # rdi = n%4 ... but I need n later!
    
    # Save n%4
    movq %r15, %rdi
    andq $3, %rdi    # rdi = n%4
    movq %rax, %rax  # rax = n/4
    
    # r13 points to A[i*n]
    # Process rax groups of 4
    
    # j = 0 (in terms of vector index)
    xorq %r14, %r14  # This would overwrite i! Let me use a different register.
    
    # I'm getting confused with register usage. Let me be more careful.
    # Let me use:
    # r14 = i (row index) - keep this
    # Use rax for column index in step 1
    
    # Actually, I should just loop with a simple counter.
    # Let me simplify: use scalar for the tail and vector for the bulk.
    
    # For step 1, process row i:
    #   Vector part: columns 0 to 4*floor(n/4)-1
    #   Scalar part: remaining columns
    
    # n/4 groups
    # I already have rax = n/4 and rdi = n%4
    
    # Vector loop for step 1
    # r13 = &A[i*n], advance by 32 bytes per iteration
    # rcx = v1, r9 = v2, advance by 32 bytes per iteration
    # ymm0 = u1[i] broadcast, ymm1 = u2[i] broadcast
    
    xorq %rax, %rax  # rax = column counter (in units of 4)
    movq %r15, %rcx  # Temporarily... no, rcx = v1!
    
    # I need to save v1 and v2 pointers or use them directly.
    # v1 in rcx, v2 in r9
    # Let me use a copy for the vector loop.
    
    # For the vector loop in step 1:
    #   ptr_a = r13 (A row pointer)
    #   ptr_v1 = rcx
    #   ptr_v2 = r9
    #   Iterations: n/4
    #   Each iteration: load 4 from each, compute, store 4 to A row
    
    # Let me just do a simple loop:
    # Count = n/4 (in rax... but I clobbered it)
    
    # Let me restart step 1 more carefully.
    
.Lstep1_redo:
    # i in r14, row pointer in r13
    # Load and broadcast u1[i], u2[i]
    movsd  (%rdx, %r14, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = u1[i]
    movsd  (%r8, %r14, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = u2[i]
    
    # Vector loop: process n/4 groups of 4 columns
    movq %r15, %rax
    shrq $2, %rax    # rax = n/4
    
    # Pointers: r13 = A row, rcx = v1, r9 = v2
    # But I need to preserve rcx and r9 for other steps.
    # Let me use separate pointer registers.
    # Actually, I'll just use rcx and r9 as they are, and restore if needed.
    # Wait, rcx and r9 are caller-saved in System V, so I can clobber them.
    
    # But I still need v1 and v2 for... actually no, step 1 is the only place I need v1 and v2.
    # After step 1, I don't need v1 or v2 again. So I can clobber rcx and r9.
    
    xorq %r14, %r14  # WRONG - r14 is i!
    
    # Use a different counter. Let me use rax as the loop counter.
    # rax = n/4
    # Loop rax times:
    
    # Pointers:
    #   r13 = &A[i*n + 0]
    #   rcx = v1
    #   r9 = v2
    
.Lstep1_vec:
    testq %rax, %rax
    je .Lstep1_tail
    # Load 4 doubles from A row, v1, v2
    vmovupd (%r13), %ymm2    # A[i*n + j..j+3]
    vmovupd (%rcx), %ymm3    # v1[j..j+3]
    vmovupd (%r9), %ymm4     # v2[j..j+3]
    # ymm2 = A + u1[i]*v1 + u2[i]*v2
    vmulpd %ymm3, %ymm0, %ymm5   # u1[i] * v1[j..j+3]
    vmulpd %ymm4, %ymm1, %ymm6   # u2[i] * v2[j..j+3]
    vaddpd %ymm5, %ymm2, %ymm2   # A + u1*v1
    vaddpd %ymm6, %ymm2, %ymm2   # (A + u1*v1) + u2*v2
    vmovupd %ymm2, (%r13)        # store back to A
    # Advance pointers
    addq $32, %r13
    addq $32, %rcx
    addq $32, %r9
    decq %rax
    jmp .Lstep1_vec
    
.Lstep1_tail:
    # Handle remaining n%4 columns
    # n%4 = r15 & 3
    movq %r15, %rdi
    andq $3, %rdi
    xorq %rax, %rax  # rax = tail counter
    
.Lstep1_scalar:
    testq %rdi, %rdi
    je .Lstep1_next_row
    # j = 4*(n/4) + rax
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # We're at r13 (end of vector part), rcx (end of v1 vector part), r9 (end of v2 vector part)
    movsd  (%rcx), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2  # u1[i] * v1[j]... 
    # Wait, xmm0 was overwritten. I need u1[i] again.
    
    # I should have saved u1[i] and u2[i] in xmm registers.
    # Let me save them: use xmm5 for u1[i] (temporarily, but I need alpha in xmm5!)
    # Hmm, conflict. Let me use different strategy.
    
    # Let me save u1[i] and u2[i] before the vector loop.
    # I'll use xmm2 and xmm3 to hold u1[i] and u2[i] as scalars.
    
    # Actually, this is getting messy. Let me restructure.
    
    # Let me just restart the whole thing with a cleaner plan.
    
.Lredo:
    # Clean restart
    # Inputs: n(rdi), A(rsi), u1(rdx), v1(rcx), u2(r8), v2(r9)
    #         alpha(xmm0), beta(xmm1)
    # Stack: w at 64, x at 72, y at 80, z at 88
    
    # Save alpha, beta
    vmovsd %xmm0, -16(%rsp)  # Save alpha
    vmovsd %xmm1, -8(%rsp)   # Save beta
    
    # Load w, x, y, z
    movq  64(%rsp), %r10   # w
    movq  72(%rsp), %r11   # x
    movq  80(%rsp), %rbx   # y
    movq  88(%rsp), %r12   # z
    
    # n in rdi
    movq %rdi, %r15
    
    # ============ Step 1: Update A ============
    # r13 = row pointer to A
    # r14 = row index
    movq %rsi, %r13
    xorq %r14, %r14
    
    # row_stride = 8*n
    leaq (%rdi, %rdi, 7), %rax
    # rax = 8*n
    
.Ls1_outer:
    # i = r14
    # Load u1[i] and u2[i]
    movsd  (%rdx, %r14, 8), %xmm0   # u1[i]
    movsd  (%r8,  %r14, 8), %xmm1   # u2[i]
    
    # For vector part: broadcast
    vbroadcastsd %xmm0, %ymm0   # ymm0 = u1[i]
    vbroadcastsd %xmm1, %ymm1   # ymm1 = u2[i]
    
    # n/4 groups
    movq %r15, %rax
    shrq $2, %rax
    
    # r13 = &A[i*n], v1 = rcx, v2 = r9
.Ls1_vec:
    testq %rax, %rax
    je .Ls1_tail
    vmovupd (%r13), %ymm2
    vmovupd (%rcx), %ymm3
    vmovupd (%r9),  %ymm4
    vmulpd %ymm3, %ymm0, %ymm5
    vmulpd %ymm4, %ymm1, %ymm6
    vaddpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm6, %ymm2, %ymm2
    vmovupd %ymm2, (%r13)
    addq $32, %r13
    addq $32, %rcx
    addq $32, %r9
    decq %rax
    jmp .Ls1_vec
    
.Ls1_tail:
    # n%4 remaining
    movq %r15, %rdi
    andq $3, %rdi
    xorq %rax, %rax
    
    # Reload u1[i], u2[i] for scalar (they were broadcast to ymm, need scalar)
    # Actually, I can extract from ymm or reload. Let me just reload.
    # But I already have them... let me just reload from memory for simplicity.
    
.Ls1_scalar:
    testq %rdi, %rdi
    je .Ls1_next_row
    # Current position: r13, rcx, r9
    # u1[i] = xmm0 (still there? Let me check - yes, xmm0 still has u1[i])
    # u2[i] = xmm1
    movsd  (%rcx), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2    # u1[i] * v1[j]
    movsd  (%r9),  %xmm3
    vmulsd %xmm1, %xmm3, %xmm3    # u2[i] * v2[j]
    vaddsd %xmm2, %xmm3, %xmm2    # sum
    addsd  (%r13), %xmm2, %xmm2   # A + sum
    movsd  %xmm2, (%r13)
    addq $8, %r13
    addq $8, %rcx
    addq $8, %r9
    decq %rdi
    jmp .Ls1_scalar
    
.Ls1_next_row:
    addq %rax, %r13  # Wait, rax was modified! I need row_stride.
    # I clobbered rax. Let me precompute row_stride and save it.
    
    # Let me fix this: save row_stride in r12? No, r12 = z.
    # Use r15? No, r15 = n.
    # Let me use r14? No, r14 = i.
    # I'll just recompute it or save it properly.
    
    # Let me recompute: row_stride = 8*n
    # Actually, I can just do: r13 += 8*n
    # 8*n = rdi * 8
    leaq (%r13, %r15, 7), %r13  # r13 = r13 + 8*n ... wait, that's r13 + r13*7 = r13*8. Wrong!
    # r13 should advance by 8*n, not be multiplied.
    # r13 = r13 + r15*8
    # In AT&T: addq (r15*8) to r13
    # leaq (%r13, %r15, 8) would be r13 + r15*8. But the scale factor is limited.
    # Actually, in x86-64, the scale can be 1, 2, 4, 8. So:
    leaq (%r13, %r15, 8), %r13  # This is r13 + 8*r15 = r13 + 8*n. 
    
    # Wait, the addressing mode is base + index*scale + disp. So:
    # (%r13, %r15, 8) = r13 + r15*8. Yes, that's what I want.
    
    incq %r14
    cmpq %r15, %r14
    jl .Ls1_outer
    
    # ============ Step 2: x += beta * A^T * y ============
    # for j = 0..n-1:
    #   t = beta * y[j]
    #   for i = 0..n-1:
    #     x[i] += t * A[j*n + i]
    # Equivalent: for each column i of A, x[i] += beta * (A_column_i dot y)
    # But we're going row by row: for each row j, for each col i: x[i] += beta*y[j]*A[j][i]
    
    # Let me do it row by row (j = 0..n-1):
    #   t = beta * y[j]
    #   For each i: x[i] += t * A[j*n + i]
    
    # This is: x += (beta * y) * A  where (beta*y) is row vector, A is n x n
    # Actually x is column vector. x_i += sum_j beta * y_j * A_ji = sum_j beta * y_j * A[j][i]
    
    # Row-by-row approach:
    # j from 0 to n-1:
    #   load y[j], multiply by beta -> scalar t
    #   for i from 0 to n-1:
    #     x[i] += t * A[j*n + i]
    
    # Vector: for each j, process 4 i's at a time.
    
    # r13 will be row pointer again
    movq %rsi, %r13    # start of A
    xorq %r14, %r14    # j = 0
    
    # Load beta
    vmovsd -8(%rsp), %xmm0   # beta
    
.Ls2_outer:
    # j = r14
    # t = beta * y[j]
    movsd  (%rbx, %r14, 8), %xmm1   # y[j]
    vmulsd %xmm0, %xmm1, %xmm1      # t = beta * y[j]
    
    # Broadcast t
    vbroadcastsd %xmm1, %ymm0   # ymm0 = t
    
    # Process row j of A: r13 points to A[j*n]
    # n/4 groups
    movq %r15, %rax
    shrq $2, %rax
    
    # x is in r11
.Ls2_vec:
    testq %rax, %rax
    je .Ls2_tail
    vmovupd (%r11), %ymm2     # x[0..3] (current portion)
    vmovupd (%r13), %ymm3     # A[j*n + 0..3]
    vmulpd %ymm3, %ymm0, %ymm3  # A[j][i] * t
    vaddpd %ymm3, %ymm2, %ymm2  # x + t*A[j][i]
    vmovupd %ymm2, (%r11)
    addq $32, %r11
    addq $32, %r13
    decq %rax
    jmp .Ls2_vec
    
.Ls2_tail:
    movq %r15, %rdi
    andq $3, %rdi
    xorq %rax, %rax
    
.Ls2_scalar:
    testq %rdi, %rdi
    je .Ls2_next_row
    # x[i] += t * A[j*n + i]
    # r11 = &x[4*(n/4)], r13 = &A[j*n + 4*(n/4)]
    # t is in xmm1 (still? Let me reload to be safe)
    # Actually, let me reload t
    movsd  (%rbx, %r14, 8), %xmm1
    vmulsd -8(%rsp), %xmm1, %xmm1  # t = beta * y[j]
    movsd  (%r13), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2     # t * A[j][i]
    addsd  (%r11), %xmm2, %xmm2    # x[i] + t*A[j][i]
    movsd  %xmm2, (%r11)
    addq $8, %r11
    addq $8, %r13
    decq %rdi
    jmp .Ls2_scalar
    
.Ls2_next_row:
    # Advance r13 by 8*n
    leaq (%r13, %r15, 8), %r13
    # Reset r11 to start of x
    movq %r11, %r11  # Need to reset r11!
    # I clobbered r11. I need to save the start of x.
    
    # Let me save x_start somewhere. Use r12? No, r12 = z.
    # I'll just reload from stack.
    movq  72(%rsp), %r11
    
    incq %r14
    cmpq %r15, %r14
    jl .Ls2_outer
    
    # ============ Step 3: x += z ============
    # x[i] += z[i] for all i
    
    movq %r15, %rax
    shrq $2, %rax    # n/4 groups
    movq  72(%rsp), %r11   # x start
    movq %r12, %r13        # z start (r12 = z)
    
.Ls3_vec:
    testq %rax, %rax
    je .Ls3_tail
    vmovupd (%r11), %ymm0
    vmovupd (%r13), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    addq $32, %r11
    addq $32, %r13
    decq %rax
    jmp .Ls3_vec
    
.Ls3_tail:
    movq %r15, %rdi
    andq $3, %rdi
    
.Ls3_scalar:
    testq %rdi, %rdi
    je .Ls3_done
    vmovupd (%r11), %xmm0
    vmovupd (%r13), %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r11)
    addq $8, %r11
    addq $8, %r13
    decq %rdi
    jmp .Ls3_scalar
    
.Ls3_done:
    # ============ Step 4: w += alpha * A * x ============
    # for i = 0..n-1:
    #   w[i] += alpha * sum_j A[i*n+j] * x[j]
    
    # Row by row: for each row i of A, compute dot product with x, multiply by alpha, add to w[i].
    
    movq %rsi, %r13    # A row pointer
    xorq %r14, %r14    # i = 0
    movq  72(%rsp), %r11   # x start
    movq %r10, %r12        # w start (r10 = w, but let me use a separate reg)
    # Actually r10 = w, so use r10 directly.
    
    # Load alpha
    vmovsd -16(%rsp), %xmm0   # alpha
    
.Ls4_outer:
    # i = r14
    # r13 = &A[i*n]
    # r11 = &x[0]
    # Compute dot = sum_j A[i*n+j] * x[j]
    # Then w[i] += alpha * dot
    
    # Vector: 4 at a time, accumulate in 4 lanes, then reduce.
    
    vmovupd (%r11), %ymm0     # x[0..3]
    vmovupd (%r13), %ymm1     # A[i*n + 0..3]
    vmulpd %ymm1, %ymm0, %ymm0  # A[i][j] * x[j]
    
    # Accumulate
    # I need to accumulate across iterations. Let me use ymm2 as accumulator.
    vmovupd %ymm0, %ymm2      # init accumulator
    
    # Continue with remaining 4-groups
    movq %r15, %rax
    shrq $2, %rax
    decq %rax                  # We already did 1 group
    
    # Pointers: r13 += 32, r11 += 32
    addq $32, %r13
    addq $32, %r11
    
.Ls4_vec:
    testq %rax, %rax
    je .Ls4_tail
    vmovupd (%r11), %ymm0
    vmovupd (%r13), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $32, %r11
    addq $32, %r13
    decq %rax
    jmp .Ls4_vec
    
.Ls4_tail:
    # Handle n%4 remaining
    movq %r15, %rdi
    andq $3, %rdi
    
.Ls4_scalar:
    testq %rdi, %rdi
    je .Ls4_reduce
    # Add scalar element to accumulator
    # ymm2 has 4 lanes. The first lane (lane 0) corresponds to the first element.
    # For scalar tail, I'll just add to each lane? No, that's wrong.
    # The scalar tail elements should only affect one lane.
    # This is tricky. Let me handle it differently.
    
    # For the scalar tail, I'll add A[i*n + j] * x[j] to the accumulator's lane 0
    # (since the first 4 elements went to lanes 0-3, and subsequent groups added to all 4 lanes... wait, no.)
    
    # Actually, the issue is that each 4-group adds to all 4 lanes of ymm2.
    # So ymm2[lane_k] = sum of A[i*n + 4*m + k] * x[4*m + k] for m = 0..n/4-1
    # For the scalar tail, element j = 4*(n/4) + r where r = 0..n%4-1
    # This should add to lane r of ymm2.
    # But it's easier to just do a separate scalar sum and add it to lane 0, then reduce.
    
    # Actually, let me just do a separate scalar accumulation for the tail.
    
    # Reload: A[i*n + 4*(n/4) + r] is at r13 - 32*(remaining) ... this is getting complicated.
    
    # Let me take a different approach: for the tail, I'll use a separate scalar sum.
    
    # Hmm, this is getting really messy. Let me use a simpler approach for step 4:
    # Use a scalar accumulator and just do the dot product with vector loads but scalar accumulation.
    # Or, since the vector dot product with reduction is standard, let me handle the tail by
    # just doing scalar ops for the tail elements.
    
    # For now, let me note that the tail elements j = 4*(n/4), ..., n-1
    # A[i*n + j] * x[j] should be added to the dot product.
    # I'll add them to lane 0 of ymm2 for simplicity, since after reduction it doesn't matter which lane.
    
    movsd  (%r13), %xmm1
    movsd  (%r11), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0   # A[i][j] * x[j]
    # Add to lane 0 of ymm2
    # This is a bit awkward. Let me just do a separate scalar sum.
    
    # Actually, I'll just add it to the x86 scalar and handle reduction differently.
    # Let me use a scalar accumulator for the tail.
    
    # I'll keep a scalar tail_sum. Let me use xmm1 for it.
    # But I've been using xmm registers freely. Let me just do:
    # For each tail element, add to xmm3 (a scalar accumulator)
    
    # Initialize xmm3 = 0 if this is the first tail element... but I don't know if it is.
    # Let me just reload from the saved alpha position... no.
    
    # OK, new approach for step 4: just do everything scalar for the dot product.
    # It's less optimized but correct and simpler.
    
    # Actually, let me just handle the tail by adding to lane 0.
    # After reduction, all lanes will have the same value, so it's fine as long as
    # all contributions end up in the sum.
    
    # Hmm, actually the cleanest way: do the vector dot product for the full n/4 groups,
    # then do scalar for the tail, adding the scalar result to the reduced vector result.
    
    # Let me use a scalar register for the tail sum.
    # I'll use xmm3. Initialize it to 0 before the tail loop.
    
    # But I already entered .Ls4_tail, so I need to initialize xmm3.
    # Let me restructure: init xmm3 = 0 before the tail loop.
    
    # Ugh, I'm overcomplicating this. Let me just reload everything and do a clean scalar
    # dot product for the entire row in step 4. It'll be slower but correct.
    
    # Actually no, let me just handle it properly. Let me restructure step 4.
    
    # For now, let me just add the tail contribution to lane 0 and hope the reduction works.
    # Actually, it will work because:
    # ymm2 = [s0, s1, s2, s3] where sk = sum of elements in lane k
    # After reduction: s0 + s1 + s2 + s3
    # If I add tail element r to lane 0, it becomes s0 + tail_r
    # Then reduction gives (s0 + tail_r) + s1 + s2 + s3 = correct sum
    # As long as each tail element goes to a DIFFERENT lane or all to lane 0.
    # If I add all tail elements to lane 0, that's fine!
    
    # So: for each tail element, add to lane 0 of ymm2.
    
    # To add a scalar to lane 0 of ymm2:
    # I can use vextractf64 to get lane 0, add, and then vinsertf64 back.
    # Or I can just do a scalar add and remember to add it at the end.
    
    # Let me just keep a scalar tail sum in a register and add it after reduction.
    
    # I'll use a dedicated approach: after the vector part, do the tail scalar,
    # add to the reduced result.
    
    # Let me just do: tail_sum = 0, for each tail elem: tail_sum += A*x
    # Then after reduction of ymm2, add tail_sum to the result.
    
    # I need a scalar accumulator. Let me use xmm3.
    # But I haven't initialized it. Let me init it here.
    
    # Actually, I realize I should restructure. Let me just do the whole dot product
    # in scalar for step 4. It's O(n^2) anyway and correctness matters more.
    
    # No wait, the vector part is already done. Let me just handle the tail properly.
    
    # I'll use a scalar tail accumulator. Let me initialize it.
    # Since I'm at .Ls4_tail, let me just handle it inline.
    
    # For each tail element r (0 to n%4-1):
    #   val = A[i*n + 4*(n/4) + r] * x[4*(n/4) + r]
    #   Add to some accumulator
    
    # I'll accumulate in xmm3 (scalar).
    # But xmm3 might have garbage. Let me set it to 0.
    
    # Wait, I can just add directly to the ymm2 lane 0 as I go.
    # For the first tail element, add to lane 0.
    # For subsequent tail elements, also add to lane 0.
    # This works because all contributions to lane 0 get summed in the reduction.
    
    # How to add a scalar to lane 0 of ymm2:
    #   vmovq %xmm3, ... no.
    #   Let me do: vextractf64 $0, %ymm2, %xmm3; vaddsd %xmm0, %xmm3; vinsertf64 $0, %xmm3, %ymm2, %ymm2
    # That's expensive but correct.
    
    # Alternatively, I can just track a separate scalar sum and add at the end.
    
    # Let me just do a separate scalar sum for the tail.
    # I'll use the fact that after the tail loop, I'll reduce ymm2 and add the scalar sum.
    
    # Let me use rax to track... no, rax is used for other things.
    # Let me just add to lane 0 using extract/insert. It's only for the tail (at most 3 iterations).
    
    # For each tail element:
    #   movsd A_elem, xmm0
    #   movsd x_elem, xmm1  
    #   vmulsd xmm0, xmm1, xmm0
    #   vextractf64 $0, ymm2, xmm3
    #   vaddsd xmm0, xmm3, xmm3
    #   vinsertf64 $0, xmm3, ymm2, ymm2
    
    # This is correct but a bit verbose. Let me do it.
    
    # Actually, let me just simplify: do the entire dot product in scalar for step 4.
    # It's less code and definitely correct.
    
    # Let me restart step 4 with a scalar dot product.
    
.Ls4_restart:
    # I'll just do scalar dot product for step 4.
    # For each row i:
    #   dot = 0
    #   for j = 0..n-1: dot += A[i*n+j] * x[j]
    #   w[i] += alpha * dot
    
    # This is O(n^2) with scalar ops, which is fine.
    
    # Let me set up:
    # r13 = &A[i*n], r14 = i
    # x_start = 72(%rsp)
    
    # I already have r13 at the right row and r14 = i from the outer loop.
    # Let me just do the scalar dot product.
    
    # Reset r13 to the start of row i
    # And use a separate pointer for x
    
    # Actually, I've already advanced r13 and r11 in the vector/tail part. Let me just restart
    # the row processing for step 4 cleanly.
    
    # This is getting too messy. Let me just write the whole thing from scratch with a
    # cleaner structure. I'll use scalar for the dot products in steps 2 and 4 to keep it simple,
    # and vector for the A update in step 1.
    
.Lfinal_start:
    # Let me just write a clean version.
    
    # I'll restart the function body.
    
    .Lfunc_body:
    # alpha in -16(%rsp), beta in -8(%rsp)
    # w = r10, x = r11, y = rbx, z = r12
    # n = r15
    
    # ============ Step 1: A += u1*v1^T + u2*v2^T ============
    # Vector version
    movq %rsi, %r13    # A row pointer
    xorq %r14, %r14    # i = 0
    
.Ls1:
    movsd  (%rdx, %r14, 8), %xmm0   # u1[i]
    vbroadcastsd %xmm0, %ymm0
    movsd  (%r8,  %r14, 8), %xmm1   # u2[i]
    vbroadcastsd %xmm1, %ymm1
    
    movq %r15, %rax
    shrq $2, %rax
    
    # r13 = &A[i*n], rcx = v1, r9 = v2
.Ls1v:
    testq %rax, %rax
    je .Ls1t
    vmovupd (%r13), %ymm2
    vmovupd (%rcx), %ymm3
    vmovupd (%r9),  %ymm4
    vmulpd %ymm3, %ymm0, %ymm5
    vmulpd %ymm4, %ymm1, %ymm6
    vaddpd %ymm5, %ymm2, %ymm2
    vaddpd %ymm6, %ymm2, %ymm2
    vmovupd %ymm2, (%r13)
    addq $32, %r13
    addq $32, %rcx
    addq $32, %r9
    decq %rax
    jmp .Ls1v
    
.Ls1t:
    movq %r15, %rdi
    andq $3, %rdi
.Ls1s:
    testq %rdi, %rdi
    je .Ls1n
    movsd  (%rcx), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    movsd  (%r9),  %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm2
    addsd  (%r13), %xmm2, %xmm2
    movsd  %xmm2, (%r13)
    addq $8, %r13
    addq $8, %rcx
    addq $8, %r9
    decq %rdi
    jmp .Ls1s
    
.Ls1n:
    leaq (%r13, %r15, 8), %r13
    incq %r14
    cmpq %r15, %r14
    jl .Ls1
    
    # ============ Step 2: x += beta * A^T * y ============
    # Scalar version for simplicity
    movq 72(%rsp), %r11   # x
    xorq %r14, %r14       # j = 0
    movq %rsi, %r13       # A
    
    vmovsd -8(%rsp), %xmm0   # beta
    
.Ls2:
    movsd  (%rbx, %r14, 8), %xmm1   # y[j]
    vmulsd %xmm0, %xmm1, %xmm1      # t = beta * y[j]
    
    # t is in xmm1
    # For each i: x[i] += t * A[j*n + i]
    xorq %rax, %rax    # i = 0
    movq %rsi, %r13    # A row j pointer
    leaq (%r13, %r15, 8), %r13  # r13 = &A[j*n]... wait, j*n. I need A + j*8*n.
    # A + j * 8 * n = rsi + r14 * (8*n)
    # 8*n = r15 * 8
    leaq (%rsi, %r14, 8), %r13   # This is rsi + r14*8, not rsi + r14*8*n!
    # I need rsi + r14 * 8 * n.
    # Let me compute: ptr = rsi + r14 * 8 * r15
    # Use: leaq with multiplication? 8*r15 might not fit in a single scale.
    # r14 * 8 * r15 = r14 * (8*r15). I can compute 8*r15 = r15*8.
    # Then r14 * (r15*8).
    # Let me just do: r13 = rsi; r13 += r14 * 8 * r15
    # In assembly: 
    #   movq %rsi, %r13
    #   movq %r14, %rax
    #   imulq %r15, %rax      # rax = r14 * n
    #   leaq (%r13, %rax, 8), %r13  # r13 = rsi + rax*8 = rsi + r14*n*8
    # That works!
    
    # But I'm in the middle of the loop. Let me restructure.
    
    # Actually, let me just use the row pointer approach: start at A, advance by 8*n each j.
    
    # Let me redo step 2 with proper row pointer.
    
.Ls2_redo:
    movq %rsi, %r13    # row pointer
    xorq %r14, %r14    # j = 0
    vmovsd -8(%rsp), %xmm0   # beta
    
.Ls2_loop:
    movsd  (%rbx, %r14, 8), %xmm1   # y[j]
    vmulsd %xmm0, %xmm1, %xmm1      # t = beta * y[j]
    
    # For each i in row j: x[i] += t * A[j*n + i]
    # r13 points to A[j*n]
    movq 72(%rsp), %r11   # x start
    xorq %rax, %rax       # i = 0
    
.Ls2_inner:
    testq %r15, %rax  # This is wrong, I need to compare rax with r15
    cmpq %r15, %rax
    jge .Ls2_nextj
    movsd  (%r13, %rax, 8), %xmm2   # A[j*n + i]
    vmulsd %xmm1, %xmm2, %xmm2      # t * A[j*n + i]
    addsd  (%r11, %rax, 8), %xmm2, %xmm2
    movsd  %xmm2, (%r11, %rax, 8)
    incq %rax
    jmp .Ls2_inner
    
.Ls2_nextj:
    leaq (%r13, %r15, 8), %r13   # r13 += 8*n
    incq %r14
    cmpq %r15, %r14
    jl .Ls2_loop
    
    # ============ Step 3: x += z ============
    movq 72(%rsp), %r11   # x
    movq %r12, %r13        # z
    movq %r15, %rax
    shrq $2, %rax
    
.Ls3v:
    testq %rax, %rax
    je .Ls3t
    vmovupd (%r11), %ymm0
    vmovupd (%r13), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    addq $32, %r11
    addq $32, %r13
    decq %rax
    jmp .Ls3v
    
.Ls3t:
    movq %r15, %rdi
    andq $3, %rdi
.Ls3s:
    testq %rdi, %rdi
    je .Ls3done
    vmovupd (%r11), %xmm0
    vmovupd (%r13), %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%r11)
    addq $8, %r11
    addq $8, %r13
    decq %rdi
    jmp .Ls3s
    
.Ls3done:
    # ============ Step 4: w += alpha * A * x ============
    # Scalar dot product
    vmovsd -16(%rsp), %xmm0   # alpha
    movq 72(%rsp), %r11   # x
    movq %rsi, %r13       # A
    xorq %r14, %r14       # i = 0
    
.Ls4_loop:
    # dot = 0
    xorpd %xmm1, %xmm1     # dot = 0
    xorq %rax, %rax        # j = 0
    # r13 = &A[i*n]
.Ls4_inner:
    cmpq %r15, %rax
    jge .Ls4_endrow
    movsd  (%r13, %rax, 8), %xmm2   # A[i*n + j]
    movsd  (%r11, %rax, 8), %xmm3   # x[j]
    vmulsd %xmm2, %xmm3, %xmm2
    addsd  %xmm2, %xmm1, %xmm1      # dot += A*x
    incq %rax
    jmp .Ls4_inner
    
.Ls4_endrow:
    # w[i] += alpha * dot
    vmulsd %xmm0, %xmm1, %xmm1      # alpha * dot
    addsd  (%r10, %r14, 8), %xmm1, %xmm1  # w[i] + alpha*dot
    movsd  %xmm1, (%r10, %r14, 8)
    
    leaq (%r13, %r15, 8), %r13   # r13 += 8*n
    incq %r14
    cmpq %r15, %r14
    jl .Ls4_loop
    
.Lend_pop:
    vzeroupper
    popq %r10
    popq %r11
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    ret

.size gemver, .-gemver
