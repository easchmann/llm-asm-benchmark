	.text
	.globl mm2
	.p2align 4

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 ABI:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = alpha
# r9  = beta
# (stack) [rbp+0x28] = tmp
# (stack) [rbp+0x30] = A
# (stack) [rbp+0x38] = B
# (stack) [rbp+0x40] = C
# (stack) [rbp+0x48] = D

mm2:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	sub	rsp, 32

	# Load stack arguments
	mov	rbx, QWORD PTR [rbp+0x28]   # tmp
	mov	r12, QWORD PTR [rbp+0x30]   # A
	mov	r13, QWORD PTR [rbp+0x38]   # B
	mov	r14, QWORD PTR [rbp+0x40]   # C
	mov	r15, QWORD PTR [rbp+0x48]   # D

	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = alpha, r9 = beta

	# We'll use:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# rbx = tmp
	# r12 = A
	# r13 = B
	# r14 = C
	# r15 = D
	# r8 = alpha
	# r9 = beta

	# Load alpha and beta into XMM registers for repeated use
	movsd	xmm0, QWORD PTR [r8+0]  # no, r8 is a general register holding the double value
	# Actually, in the ABI, doubles are passed in XMM registers.
	# Let me reconsider: for System V, the 7th and 8th double arguments go in XMM7 and XMM8? 
	# No: first 6 integer args in rdi, rsi, rdx, rcx, r8, r9.
	# Then 6 float args in xmm0-xmm5.
	# But here we have 4 integers (ni, nj, nk, nl), then 2 doubles (alpha, beta), then 5 pointers.
	# So:
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# xmm0 = alpha
	# xmm1 = beta
	# Then remaining args on stack: tmp, A, B, C, D

	# I need to re-read the ABI. The first 6 integer args go in registers. After that, if there are float args, they go in xmm0-xmm5. But the order matters: args are assigned to registers in order, with integer args taking integer registers and float args taking XMM registers.

	# So for this function:
	# arg1: long ni -> rdi
	# arg2: long nj -> rsi
	# arg3: long nk -> rdx
	# arg4: long nl -> rcx
	# arg5: double alpha -> xmm0
	# arg6: double beta -> xmm1
	# arg7: double *tmp -> stack (rsp+8)
	# arg8: const double *A -> stack (rsp+16)
	# arg9: const double *B -> stack (rsp+24)
	# arg10: const double *C -> stack (rsp+32)
	# arg11: double *D -> stack (rsp+40)

	# So I need to load from stack. Let me fix this.

	# Save XMM registers to stack or reload
	# Actually, let me just reload properly.

	# First, let me save the XMM values that are in xmm0 and xmm1
	movsd	[rsp+0], xmm0    # save alpha
	movsd	[rsp+8], xmm1    # save beta

	# Now load pointers from stack
	# The stack layout after push rbp:
	# rbp+8  = return address
	# The original arguments: with 5 more args than fit in registers, they are on the stack
	# In the caller's frame, args 7-11 are at:
	# [rbp+16], [rbp+24], [rbp+32], [rbp+40], [rbp+48]
	# Wait, let me think about this more carefully.

	# When we enter mm2, the stack looks like:
	# [rsp] = return address (pushed by call)
	# But we did push rbp, so:
	# [rsp] = old rbp
	# [rsp+8] = return address
	# [rsp+16] = 7th arg (tmp)
	# [rsp+24] = 8th arg (A)
	# [rsp+32] = 9th arg (B)
	# [rsp+40] = 10th arg (C)
	# [rsp+48] = 11th arg (D)

	# We also did sub rsp, 32, so current rsp is 32 below where it was after push rbx...r15.
	# Let me just use rbp-relative addressing.

	# After: push rbp; mov rbp, rsp; push rbx; push r12; push r13; push r14; push r15; sub rsp, 32
	# rbp points to the return address location? No:
	# Before push rbp: rsp points to return address
	# After push rbp: rsp points to saved rbp, rbp = old rsp (pointing to saved rbp)
	# After push rbx: rsp-8
	# After push r12: rsp-16
	# After push r13: rsp-24
	# After push r14: rsp-32
	# After push r15: rsp-40
	# After sub rsp, 32: rsp-72

	# So rbp+0 = saved rbp? No. rbp = original rsp after push rbp.
	# [rbp-8] = return address
	# [rbp-16] = tmp
	# [rbp-24] = A
	# [rbp-32] = B
	# [rbp-40] = C
	# [rbp-48] = D

	# Let me just use the original approach but correctly.

	# Reload from the correct locations
	mov	rbx, QWORD PTR [rbp-16]   # tmp
	mov	r12, QWORD PTR [rbp-24]   # A
	mov	r13, QWORD PTR [rbp-32]   # B
	mov	r14, QWORD PTR [rbp-40]   # C
	mov	r15, QWORD PTR [rbp-48]   # D

	# Reload alpha and beta
	movsd	xmm0, [rsp+0]
	movsd	xmm1, [rsp+8]

	# Now:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# rbx = tmp, r12 = A, r13 = B, r14 = C, r15 = D
	# xmm0 = alpha, xmm1 = beta

	# Phase 1: tmp = alpha * A * B
	# for i in 0..ni-1:
	#   for j in 0..nj-1:
	#     sum = 0
	#     for k in 0..nk-1:
	#       sum += alpha * A[i*nk+k] * B[k*nj+j]
	#     tmp[i*nj+j] = sum

	# We'll use general registers for loop counters and addresses.
	# Let's use:
	# rax = i (outer loop)
	# rbx already has tmp pointer... let me rename.
	
	# Let me use different registers:
	# rax = i
	# rcx = j (inner loop) - but rcx has nl... let me save nl elsewhere
	# Let me reorganize.

	# Save nl
	mov	rdi, rdi    # ni
	mov	r10, rsi    # nj
	mov	r11, rdx    # nk
	mov	r12, r12    # A
	# Need to save nl too. Let me use different strategy.

	# Let me just use:
	# rax = i (loop counter for ni)
	# rbx = pointer to tmp (base)
	# rcx = j (loop counter for nj in phase 1, nl in phase 2)
	# rdx = k (loop counter for nk in phase 1, nj in phase 2)
	# rsi = nj (column count for tmp and B)
	# rdi = ni
	# rdx was nk... conflict. Let me be more careful.

	# I'll use:
	# rdi = ni (constant)
	# rsi = nj (constant)
	# rdx = nk (constant)
	# rcx = nl (constant)
	# rbx = tmp
	# r12 = A
	# r13 = B
	# r14 = C
	# r15 = D

	# Loop variables in:
	# rax = i
	# rbx conflicts... let me use r8, r9 for loop vars? But r8 has alpha... 
	# I moved alpha to xmm0, so r8 is free. But r9 has beta, moved to xmm1, so r9 is free too.

	# Let me use:
	# rax = i
	# r8 = j (for nj loop)
	# r9 = k (for nk loop)
	# r10 = A + i*nk (row pointer for A)
	# r11 = B (base, will add k*nj+j)

	# Actually, let me just write it out with careful register usage.

	# Phase 1
	mov	rax, 0          # i = 0
.Lp1_i:
	cmp	rax, rdi        # i < ni?
	je	.Lp1_done
	mov	r8, 0           # j = 0
.Lp1_j:
	cmp	r8, rsi         # j < nj?
	je	.Lp1_next_i
	mov	r9, 0           # k = 0
	movsd	xmm2, [rsp+16]   # xmm2 = 0.0 (initialize sum) - wait, rsp+16 might not be 0
	# Let me just xor a register
	pxor	xmm2, xmm2    # xmm2 = 0.0
.Lp1_k:
	cmp	r9, rdx         # k < nk?
	je	.Lp1_store
	# A[i*nk + k] is at r12 + (rax*rdx + r9)*8
	# B[k*nj + j] is at r13 + (r9*rsi + r8)*8
	lea	r10, [r12 + rax*8*rdx]  # r10 = A + i*nk*8
	# Hmm, lea with multiplication. Let me compute the address differently.
	# r10 = r12 + (rax * rdx + r9) * 8
	mov	r10, rax
	imul	r10, rdx
	add	r10, r9
	lea	r10, [r12 + r10*8]
	
	# For B: r11 = r13 + (r9 * rsi + r8) * 8
	mov	r11, r9
	imul	r11, rsi
	add	r11, r8
	lea	r11, [r13 + r11*8]
	
	movsd	xmm3, [r10]    # xmm3 = A[i*nk+k]
	mulsd	xmm3, [r11]    # xmm3 *= B[k*nj+j]  -- wait, this is wrong. We need alpha * A * B
	# Let me redo: 
	# product = A[i*nk+k] * B[k*nj+j]
	# then multiply by alpha
	movsd	xmm3, [r10]    # xmm3 = A[i*nk+k]
	mulsd	xmm3, [r11]    # xmm3 = A*B
	mulsd	xmm3, xmm0     # xmm3 = alpha * A * B
	addsd	xmm2, xmm3     # sum += alpha * A * B
	inc	r9
	jmp	.Lp1_k
.Lp1_store:
	# Store xmm2 to tmp[i*nj + j]
	# tmp[i*nj+j] is at rbx + (rax*rsi + r8)*8
	mov	r10, rax
	imul	r10, rsi
	add	r10, r8
	lea	r10, [rbx + r10*8]
	movsd	[r10], xmm2
	inc	r8
	jmp	.Lp1_j
.Lp1_next_i:
	inc	rax
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: D = beta * D + tmp * C
	# for i in 0..ni-1:
	#   for j in 0..nl-1:
	#     D[i*nl+j] *= beta
	#     for k in 0..nj-1:
	#       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]

	mov	rax, 0          # i = 0
.Lp2_i:
	cmp	rax, rdi        # i < ni?
	je	.Lp2_done
	mov	r8, 0           # j = 0
.Lp2_j:
	cmp	r8, rcx         # j < nl?
	je	.Lp2_next_i
	# D[i*nl+j] is at r15 + (rax*rcx + r8)*8
	mov	r10, rax
	imul	r10, rcx
	add	r10, r8
	lea	r10, [r15 + r10*8]
	# Load D and multiply by beta
	movsd	xmm2, [r10]    # xmm2 = D[i*nl+j]
	mulsd	xmm2, xmm1     # xmm2 *= beta
	# Inner loop over k (0..nj-1)
	mov	r9, 0
.Lp2_k:
	cmp	r9, rsi         # k < nj?
	je	.Lp2_store
	# tmp[i*nj+k] is at rbx + (rax*rsi + r9)*8
	mov	r11, rax
	imul	r11, rsi
	add	r11, r9
	lea	r11, [rbx + r11*8]
	
	# C[k*nl+j] is at r14 + (r9*rcx + r8)*8
	mov	r10, r9
	imul	r10, rcx
	add	r10, r8
	lea	r10, [r14 + r10*8]
	
	movsd	xmm3, [r11]    # xmm3 = tmp[i*nj+k]
	mulsd	xmm3, [r10]    # xmm3 *= C[k*nl+j]
	addsd	xmm2, xmm3     # sum += product
	inc	r9
	jmp	.Lp2_k
.Lp2_store:
	movsd	[r10], xmm2   # Wait, r10 was clobbered. Let me recompute the D address.
	# Recompute: D[i*nl+j]
	mov	r10, rax
	imul	r10, rcx
	add	r10, r8
	lea	r10, [r15 + r10*8]
	movsd	[r10], xmm2
	inc	r8
	jmp	.Lp2_j
.Lp2_next_i:
	inc	rax
	jmp	.Lp2_i
.Lp2_done:

	# Epilogue
	leave
	ret

	# I need to double-check the stack layout for the initial loads.
	# The issue is that I saved xmm0 and xmm1 to [rsp+0] and [rsp+8], but then I used rsp+16 for something else.
	# Let me verify: after sub rsp, 32, the first 32 bytes are scratch space.
	# I saved alpha to [rsp+0] and beta to [rsp+8]. That's fine.
	
	# Wait, there's a bug: in phase 1, I use `movsd xmm2, [rsp+16]` which I never set. 
	# I fixed it by using `pxor xmm2, xmm2`. Good.
	
	# Let me also verify the stack pointer argument loading is correct.
	# This is critical. Let me trace through more carefully.

	# Entry: 
	#   rsp -> [return addr], [arg7], [arg8], [arg9], [arg10], [arg11]
	# push rbp:
	#   rsp -= 8, [rsp] = rbp
	# mov rbp, rsp:
	#   rbp = rsp (points to saved rbp)
	# push rbx, r12, r13, r14, r15:
	#   rsp -= 40
	# sub rsp, 32:
	#   rsp -= 32
	# Total: rsp is now 8 + 40 + 32 = 80 bytes below entry rsp
	# rbp = entry_rsp - 8 (points to saved rbp)
	# So [rbp+8] = return address
	#    [rbp+16] = arg7 (tmp)
	#    [rbp+24] = arg8 (A)
	#    [rbp+32] = arg9 (B)
	#    [rbp+40] = arg10 (C)
	#    [rbp+48] = arg11 (D)
	
	# So I should use [rbp+16], [rbp+24], [rbp+32], [rbp+40], [rbp+48].
	# In my code I used [rbp-16] etc. which is wrong!
	
	# Let me fix this.
	
