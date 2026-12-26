	.text
	.globl mm2
	.type mm2, @function

mm2:
	# Arguments (System V AMD64):
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %r8  = alpha (double in xmm0? No, doubles are passed in xmm registers)
	# %r9  = beta
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rdi2? No. Let me re-check.
	#
	# Actually for doubles, the first 8 integer args go in registers, and
	# floating point args go in SSE registers.
	#
	# The function signature:
	# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
	#
	# That's 4 integers + 2 doubles + 5 pointers = 11 args.
	#
	# System V AMD64 ABI:
	# Integer args: %rdi, %rsi, %rdx, %rcx, %r8, %r9, then stack
	# FP args: %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6, %xmm7, then stack
	#
	# The args are assigned in order:
	# 1. ni (long) -> %rdi
	# 2. nj (long) -> %rsi
	# 3. nk (long) -> %rdx
	# 4. nl (long) -> %rcx
	# 5. alpha (double) -> %xmm0
	# 6. beta (double) -> %xmm1
	# 7. tmp (double *) -> %rdi? No, wait.
	#
	# Let me be more careful. The integer registers are used for integer/pointer args in order,
	# and floating point registers for floating point args in order.
	#
	# Order of parameters:
	# 1. ni -> %rdi (integer)
	# 2. nj -> %rsi (integer)
	# 3. nk -> %rdx (integer)
	# 4. nl -> %rcx (integer)
	# 5. alpha -> %xmm0 (double)
	# 6. beta -> %xmm1 (double)
	# 7. tmp (double *) -> %r8 (integer/pointer)
	# 8. A (const double *) -> %r9 (integer/pointer)
	# 9. B (const double *) -> stack slot 0 (rsp+8)
	# 10. C (const double *) -> stack slot 1 (rsp+16)
	# 11. D (double *) -> stack slot 2 (rsp+24)
	#
	# Wait, I need to be more careful. The ABI says:
	# - Integer/pointer arguments: rdi, rsi, rdx, rcx, r8, r9
	# - Floating point arguments: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
	#
	# Arguments are assigned in order to the next available register of the appropriate class.
	#
	# So:
	# ni (long, integer) -> rdi
	# nj (long, integer) -> rsi
	# nk (long, integer) -> rdx
	# nl (long, integer) -> rcx
	# alpha (double, FP) -> xmm0
	# beta (double, FP) -> xmm1
	# tmp (ptr, integer) -> r8
	# A (ptr, integer) -> r9
	# B (ptr, integer) -> stack (rsp+8)
	# C (ptr, integer) -> stack (rsp+16)
	# D (ptr, integer) -> stack (rsp+24)

	# Save callee-saved registers and set up stack frame
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	lea %rsp, %rbp
	
	# Load B, C, D from stack
	mov 8(%rsp+8), %r12    # B pointer (but rsp has changed after pushes)
	# Actually after 6 pushes, rsp is at rbp - 48 (6*8)
	# Let me just use fixed offsets from rbp.
	# Original rsp+8 = B, original rsp+16 = C, original rsp+24 = D
	# After pushes, the original stack args are at rbp+8, rbp+16, rbp+24? No.
	# rbp points to the saved rbp. The caller's stack args are above.
	# Let me use rbp offsets.
	
	# After push rbp; push rbx; push r12; push r13; push r14; push r15; lea rsp,rbp
	# rbp points to the saved rbp.
	# The original stack frame base is rbp+8 (the return address)
	# The args passed on stack by caller are at rbp+8+8, rbp+8+16, rbp+8+24? 
	# No. The caller pushes args and then calls. The return address is at [rsp].
	# After push rbp, [rsp] = old rbp, [rsp+8] = return addr.
	# So caller's stack args start at rsp+16 in the new frame = rbp+8.
	# So B is at rbp+8, C at rbp+16, D at rbp+24.
	
	mov 8(%rbp), %r12     # B
	mov 16(%rbp), %r13    # C
	mov 24(%rbp), %r14    # D
	
	# Now:
	# %rdi = ni
	# %rsi = nj  
	# %rdx = nk
	# %rcx = nl
	# %xmm0 = alpha
	# %xmm1 = beta
	# %r8 = tmp
	# %r9 = A
	# %r12 = B
	# %r13 = C
	# %r14 = D
	
	# Let's also save the sizes in more convenient registers
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
	# Let's rename for clarity:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = tmp, r9 = A, r12 = B, r13 = C, r14 = D
	# xmm0 = alpha, xmm1 = beta
	
	# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# For each i in 0..ni-1, for each j in 0..nj-1:
	#   sum = 0
	#   for k in 0..nk-1:
	#     sum += A[i*nk+k] * B[k*nj+j]
	#   tmp[i*nj+j] = alpha * sum
	
	# Use vectorization if possible. Let's do a simple triple loop.
	# We can vectorize over k dimension or use SSE for parallel dot products.
	
	# Let's do a straightforward implementation with some optimization.
	# For each i, j, compute dot product of A row i and B column j.
	
	# Phase 1
	mov %rdi, %r11       # r11 = ni (outer loop)
	mov %rsi, %r10       # r10 = nj (middle loop)
	mov %rdx, %r15       # r15 = nk (inner loop)
	
	# alpha in xmm0, let's keep it there
	# beta in xmm1
	
	# We'll iterate i from 0 to ni-1
	# For each i, iterate j from 0 to nj-1
	# For each j, iterate k from 0 to nk-1
	
	# Let's use a simple scalar approach first, then optimize.
	# Actually, let's use SSE2 to process 2 doubles at a time.
	
	# i loop
	mov $0, %rax          # i = 0
	.Li_loop_start:
	cmp %r11, %rax
	jge .Lphase1_done
	
	# A row i starts at A + i*nk
	mov %r9, %rbx
	imul %rdx, %rax      # rbx = A + i * nk (but we need to be careful)
	# Actually: mov %r9, %rbx; imul %rax_temp, %rdx... let me redo
	# We need A + i * nk
	mov %r9, %rbx         # rbx = A
	mov %rax, %rcx        # rcx = i (temp, we'll restore nl later)
	mul %rdx              # rcx:rdx = i * nk, but we only want the low 64 bits? 
	# No, mul is unsigned 64x64->128. We want signed? Sizes are long (signed).
	# But sizes are positive. Let's use imul.
	# Let me redo:
	mov %r9, %rbx         # rbx = A
	mov %rax, %r11        # r11 = i
	imul %rdx, %r11     # r11 = i * nk
	add %r11, %rbx      # rbx = A + i*nk
	
	# j loop
	mov $0, %r10          # j = 0
	.Lj_loop_start:
	cmp %rsi, %r10       # compare with nj
	jge .Lnext_i
	
	# For this (i,j), compute sum = sum_k A[i*nk+k] * B[k*nj+j]
	# A row pointer: rbx + k
	# B column: B[k*nj + j], so for each k, offset is k*nj + j
	
	mov $0.0, %xmm2       # xmm2 = sum (accumulator)
	
	# k loop
	mov $0, %rax          # k = 0
	.Lk_loop_start:
	cmp %rdx, %rax       # compare with nk
	jge .Lk_loop_done
	
	# A[i*nk+k] is at [rbx + k*8]
	# B[k*nj+j] is at [B + (k*nj + j)*8]
	# Let's precompute B + j*8, then add k*nj*8 each iteration
	# Or just compute index each time.
	
	# Load A[i*nk+k]
	movsd (%rbx,%rax,8), %xmm3   # xmm3 = A[i*nk+k]
	
	# Load B[k*nj+j]
	mov %r10, %rcx             # rcx = j
	imul %rsi, %rcx          # rcx = j * nj (wait, nj is in rsi, but we're using it)
	# Actually, let's precompute base_B_j = B + j*8, and stride = nj*8
	# Let me restructure.
	
	# Hmm, this is getting complicated. Let me just compute the index.
	# B[k*nj + j]: index = k*nj + j
	mov %rax, %rcx            # rcx = k
	imul %rsi, %rcx          # rcx = k * nj
	add %r10, %rcx           # rcx = k*nj + j
	movsd (%r12,%rcx,8), %xmm4  # xmm4 = B[k*nj+j]
	
	mulpd? No, we want scalar multiply.
	
	# xmm2 += xmm3 * xmm4
	# Use mulsd then addsd
	# Actually: mulsd %xmm4, %xmm3 gives xmm3 = A*B
	# Then addsd %xmm3, %xmm2
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	inc %rax
	jmp .Lk_loop_start
	
	.Lk_loop_done:
	# tmp[i*nj + j] = alpha * sum
	# Index: i*nj + j
	mov %rax, %rcx           # rcx was modified, let's recompute
	mov %r11, %rcx           # Wait, r11 was i*nk. Let me save i differently.
	
	# I'm getting confused with register usage. Let me restart more carefully.

# Let me restart with a cleaner register allocation.

	# I'll rewrite from scratch with cleaner approach.

	# Actually, let me just write it out carefully now.

	# The code above has issues. Let me write the complete function properly.

	# I'll use a different approach: nested loops with clear register purposes.

	# Let me redo the whole function.

	.section .rodata
	# No constants needed beyond what's in code
	.section .text

mm2:
	# Save callee-saved registers
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	lea %rsp, %rbp

	# Arguments:
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
	# %xmm0 = alpha, %xmm1 = beta
	# %r8 = tmp, %r9 = A
	# %r10 = B (from stack), %r11 = C (from stack), %r12 = D (from stack)
	
	# Load B, C, D from stack
	# After 8 pushes, rsp = rbp. Original stack args are at rbp+8, rbp+16, rbp+24
	mov 8(%rbp), %r10       # B
	mov 16(%rbp), %r11      # C
	mov 24(%rbp), %r12      # D
	
	# Register allocation:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# xmm0 = alpha, xmm1 = beta
	# r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D
	# We'll use rbx, r13, r14, r15, rax, rbp as temporaries
	# Actually rbp is our frame pointer. Let's use r13, r14, r15 and rax, rbx.
	
	# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# i from 0 to ni-1
	# j from 0 to nj-1  
	# k from 0 to nk-1
	# tmp[i*nj+j] = alpha * (sum over k of A[i*nk+k] * B[k*nj+j])
	
	# For efficiency, let's process with SSE2 (2 doubles per operation).
	# But for simplicity and correctness, let's do scalar with some optimizations.
	
	# i loop
	mov $0, %r13            # i = 0
	.Lp1_i_loop:
	cmp %rdi, %r13
	jge .Lp1_done
	
	# A_row = A + i * nk
	mov %r9, %rax
	imul %rdx, %r13, %rax   # rax = i * nk
	add %r9, %rax           # Wait, rax was A? No, I moved A to rax.
	# Let me redo:
	mov %r9, %rax            # rax = A
	mov %r13, %rbx
	imul %rdx, %rbx         # rbx = i * nk
	add %rax, %rbx          # rbx = A + i * nk
	
	# j loop
	mov $0, %r14            # j = 0
	.Lp1_j_loop:
	cmp %rsi, %r14
	jge .Lp1_next_i
	
	# Compute sum = sum_k A[i*nk+k] * B[k*nj+j]
	# For each k: A_row[k] * B[k*nj+j]
	# Let's use a running sum in xmm0? No, we need alpha. Let's use xmm2.
	# But we should save/restore alpha if we use xmm0.
	
	movsd 0.0(%rip), %xmm2  # Can't do that. Use xor to zero.
	xorpd %xmm2, %xmm2      # xmm2 = 0.0
	
	mov $0, %rax            # k = 0
	.Lp1_k_loop:
	cmp %rdx, %rax
	jge .Lp1_k_done
	
	# A[i*nk+k] is at [rbx + k*8]
	movsd (%rbx,%rax,8), %xmm3   # xmm3 = A[i*nk+k]
	
	# B[k*nj+j]: index = k*nj + j
	# Compute index
	mov %rax, %rcx          # rcx = k
	imul %rsi, %rcx        # rcx = k * nj
	add %r14, %rcx         # rcx = k*nj + j
	movsd (%r10,%rcx,8), %xmm4  # xmm4 = B[k*nj+j]
	
	# xmm2 += xmm3 * xmm4
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	inc %rax
	jmp .Lp1_k_loop
	
	.Lp1_k_done:
	# tmp[i*nj+j] = alpha * xmm2
	# Index: i*nj + j
	mov %r13, %rcx
	imul %rsi, %rcx        # rcx = i * nj
	add %r14, %rcx         # rcx = i*nj + j
	mulsd %xmm0, %xmm2     # xmm2 = alpha * sum
	movsd %xmm2, (%r8,%rcx,8)  # tmp[i*nj+j] = alpha*sum
	
	inc %r14
	jmp .Lp1_j_loop
	
	.Lp1_next_i:
	inc %r13
	jmp .Lp1_i_loop
	
	.Lp1_done:
	# Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
	# i from 0 to ni-1
	# j from 0 to nl-1
	# k from 0 to nj-1
	# D[i*nl+j] = beta * D[i*nl+j] + sum over k of tmp[i*nj+k] * C[k*nl+j]
	
	mov $0, %r13            # i = 0
	.Lp2_i_loop:
	cmp %rdi, %r13
	jge .Lp2_done
	
	# tmp_row = tmp + i * nj
	# D_row = D + i * nl
	mov %r8, %rax
	mov %r13, %rbx
	imul %rsi, %rbx         # rbx = i * nj
	add %rax, %rbx          # rbx = tmp + i*nj
	
	mov %r12, %rax          # rax = D
	mov %r13, %rcx
	imul %rcx, %rdx, %rax   # Hmm, let me just compute D + i*nl
	# Actually: D + i * nl
	mov %r12, %rax          # rax = D
	imul %rcx, %rdx, %rax  # This doesn't work well. Let me use a different temp.
	
	# Let me redo:
	mov %r12, %rax           # rax = D
	mov %r13, %rbx
	imul %rcx, %rbx         # rbx = i * nl  (rcx = nl)
	add %rax, %rbx          # rbx = D + i*nl
	# But we already used rbx for tmp. Let me use different registers.
	
	# Let me use r15 for D_row and rbx for tmp_row.
	
	# Actually, let me recompute. We have:
	# r8 = tmp, r12 = D, r11 = C
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	
	# tmp_row_ptr = tmp + i * nj
	# D_row_ptr = D + i * nl
	# C is used in inner loop
	
	mov %r13, %rbx
	imul %rsi, %rbx         # rbx = i * nj
	add %r8, %rbx           # rbx = tmp + i*nj (tmp_row)
	
	mov %r13, %r15
	imul %rcx, %r15         # r15 = i * nl
	add %r12, %r15          # r15 = D + i*nl (D_row)
	
	# j loop over columns of D (0 to nl-1)
	mov $0, %r14            # j = 0
	.Lp2_j_loop:
	cmp %rcx, %r14
	jge .Lp2_next_i
	
	# For D[i][j]:
	# sum = sum_k tmp[i*nj+k] * C[k*nl+j]
	# D[i*nl+j] = beta * D[i*nl+j] + sum
	
	xorpd %xmm2, %xmm2      # sum = 0.0
	movsd (%r15,%r14,8), %xmm3  # xmm3 = D[i*nl+j] (current value)
	
	mov $0, %rax            # k = 0
	.Lp2_k_loop:
	cmp %rsi, %rax         # k < nj
	jge .Lp2_k_done
	
	# tmp[i*nj+k] is at [rbx + k*8]
	movsd (%rbx,%rax,8), %xmm4  # xmm4 = tmp[i*nj+k]
	
	# C[k*nl+j]: index = k*nl + j
	mov %rax, %rcx         # rcx = k
	imul %rcx, %rdx, %rcx  # Hmm, nl is in rcx. Conflict.
	# Let me save nl elsewhere or use a different approach.
	# I'll use rdx for nl temporarily? No, rdx = nk.
	# Let me save nl in a register.
	
	# I need to restructure. Let me save nl in r15? But r15 is D_row.
	# Let me use a different register. How about we save nl in a memory location or use rbx?
	# Actually, I can just compute the index differently.
	
	# C + k*nl + j. Let me precompute base_C_j = C + j*8, and stride = nl*8.
	# Then C[k*nl+j] is at [base_C_j + k*(nl*8)].
	
	# But I don't have base_C_j precomputed. Let me compute it.
	
	# For now, let me just be careful with register usage.
	# nl is in rcx. I need it for the index computation.
	# Let me save nl in r11? But r11 = C.
	
	# Let me use a different approach: I'll save nl in a register.
	# How about I move nl to r15 at the start of this phase?
	# But r15 is used for D_row. Let me use r14? No, r14 is j.
	
	# I think I need to reorganize. Let me use:
	# r13 = i, r14 = j, rax = k
	# rbx = tmp_row, r15 = D_row
	# r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# xmm0 = alpha, xmm1 = beta
	# xmm2 = sum, xmm3, xmm4 = temps
	
	# For the inner loop, I need nl. It's in rcx. That's fine.
	# C[k*nl+j]: I need to compute k*nl+j.
	# mov %rax, %r11  # No, r11 = C
	# Let me use a different temp register. How about I use r10? But r10 = B.
	# After phase 1, I don't need B anymore. So I can reuse r10.
	
	# Let me just be explicit:
	# In phase 2, I no longer need B (r10). So I can use r10 as a temp.
	
	mov %rax, %r10         # r10 = k (temp for index computation)
	imul %rcx, %r10        # r10 = k * nl
	add %r14, %r10         # r10 = k*nl + j
	movsd (%r11,%r10,8), %xmm5  # Hmm, I only have xmm0-xmm7. Let me use xmm4.
	
	# Wait, I'm using too many xmm registers. Let me restructure.
	
	# Let me redo phase 2 more carefully.

	# I'm overcomplicating this. Let me just write clean code with clear register usage.
	
	# I'll restart the entire function with a cleaner approach.

	# For now, let me just patch the current approach.
	
	# In the k loop of phase 2:
	# I need C[k*nl+j]. nl is in rcx. k is in rax. j is in r14.
	# Index = k*nl + j.
	
	mov %rax, %r10         # r10 = k
	imul %rcx, %r10        # r10 = k * nl
	add %r14, %r10         # r10 = k*nl + j
	movsd (%r11,%r10,8), %xmm5   # But I haven't allocated xmm5. Let me use xmm4.
	
	# I'm using xmm4 for tmp value. Let me use xmm5 for C value.
	# Actually, let me just use:
	# xmm4 = tmp[i*nj+k]
	# xmm5 = C[k*nl+j]
	# xmm4 *= xmm5
	# xmm2 += xmm4
	
	movsd (%rbx,%rax,8), %xmm4   # xmm4 = tmp[i*nj+k]
	
	mov %rax, %r10         # r10 = k
	imul %rcx, %r10        # r10 = k * nl
	add %r14, %r10         # r10 = k*nl + j
	movsd (%r11,%r10,8), %xmm5   # xmm5 = C[k*nl+j]
	
	mulsd %xmm5, %xmm4     # xmm4 = tmp * C
	addsd %xmm4, %xmm2     # xmm2 += tmp * C
	
	inc %rax
	jmp .Lp2_k_loop
	
	.Lp2_k_done:
	# D[i*nl+j] = beta * D[i*nl+j] + sum
	# xmm3 has the original D value. But I loaded it before the k loop.
	# Actually, I loaded it into xmm3 at the start of the j iteration.
	# But I used xmm3 in phase 1... no, phase 1 is done.
	
	mulsd %xmm1, %xmm3     # xmm3 = beta * D[i*nl+j]
	addsd %xmm2, %xmm3     # xmm3 = beta*D + sum
	movsd %xmm3, (%r15,%r14,8)  # D[i*nl+j] = result
	
	inc %r14
	jmp .Lp2_j_loop
	
	.Lp2_next_i:
	inc %r13
	jmp .Lp2_i_loop
	
	.Lp2_done:
	# Restore and return
	leave
	ret

	.size mm2, .-mm2
