	.file	"mm3.S"
	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	# Arguments (System V AMD64):
	# rdi = ni
	# rsi = nj
	# rdx = nk
	# rcx = nl
	# r8  = nm
	# r9  = E
	# [rsp+8]   = A
	# [rsp+16]  = B
	# [rsp+24]  = F
	# [rsp+32]  = C
	# [rsp+40]  = D
	# [rsp+48]  = G
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp
	and	rsp, -16       # align stack to 16 bytes (already aligned, but safe)

	mov	r12, rdi      # r12 = ni
	mov	r13, rsi      # r13 = nj
	mov	r14, rdx      # r14 = nk
	mov	r15, rcx      # r15 = nl
	mov	r11, r8       # r11 = nm
	mov	r10, r9       # r10 = E

	mov	rax, [rsp+8+56]   # A  (after push of 6 regs + rbp, offset adjusted)
	mov	rbx, [rsp+16+56]  # B
	mov	rcx, [rsp+24+56]  # F
	mov	rdx, [rsp+32+56]  # C
	mov	r8,  [rsp+40+56]  # D
	mov	r9,  [rsp+48+56]  # G

	# Recompute offsets properly:
	# After push rbp, rbx, r12, r13, r14, r15, the stack pointer has decreased by 6*8=48.
	# The original arguments were at:
	# rsp+0: return address (not stored in a register, but we don't need it)
	# rsp+8: ni (now in rdi originally)
	# rsp+16: nj
	# rsp+24: nk
	# rsp+32: nl
	# rsp+40: nm
	# rsp+48: E
	# rsp+56: A
	# rsp+64: B
	# rsp+72: F
	# rsp+80: C
	# rsp+88: D
	# rsp+96: G
	# But we pushed 6 registers, so the new rsp is old_rsp - 48.
	# So old_rsp = new_rsp + 48.
	# A is at old_rsp + 56 = new_rsp + 48 + 56 = new_rsp + 104
	# B is at new_rsp + 112
	# F is at new_rsp + 120
	# C is at new_rsp + 128
	# D is at new_rsp + 136
	# G is at new_rsp + 144

	# Let's re-load from the correct locations
	mov	rax, [rbp-120]  # Hmm, let me think again with rbp

	# Actually, let me use a cleaner approach. Save rbp = rsp after pushes.
	# The pushed registers are at:
	# [rbp-8]  = r15
	# [rbp-16] = r14
	# [rbp-24] = r13
	# [rbp-32] = r12
	# [rbp-40] = rbx
	# [rbp-48] = rbp (saved)
	# [rbp-56] = return address
	# [rbp-64] = G (original [rsp+48+... wait])

	# Let me just redo this more carefully.
	# Original entry:
	# rsp+0: return addr
	# rsp+8: ni
	# rsp+16: nj
	# rsp+24: nk
	# rsp+32: nl
	# rsp+40: nm
	# rsp+48: E
	# rsp+56: A
	# rsp+64: B
	# rsp+72: F
	# rsp+80: C
	# rsp+88: D
	# rsp+96: G

	# After push rbp, rbx, r12, r13, r14, r15:
	# rsp has decreased by 48.
	# rbp = current rsp.
	# So original rsp = rbp + 48.
	# A is at original rsp + 56 = rbp + 48 + 56 = rbp + 104
	# B is at rbp + 112
	# F is at rbp + 120
	# C is at rbp + 128
	# D is at rbp + 136
	# G is at rbp + 144

	mov	rax, [rbp+104]   # A
	mov	rbx, [rbp+112]   # B
	mov	rcx, [rbp+120]   # F
	mov	rdx, [rbp+128]   # C
	mov	r8,  [rbp+136]   # D
	mov	r9,  [rbp+144]   # G

	# Now:
	# r12 = ni
	# r13 = nj
	# r14 = nk
	# r15 = nl
	# r11 = nm
	# r10 = E
	# rax = A
	# rbx = B
	# rcx = F
	# rdx = C
	# r8  = D
	# r9  = G

	# --- Part 1: E = A * B ---
	# A is ni x nk, B is nk x nj, E is ni x nj
	# E[i][j] = sum_k A[i][k] * B[k][j]
	#
	# Loop over i from 0 to ni-1
	#   Loop over j from 0 to nj-1
	#     sum = 0
	#     Loop over k from 0 to nk-1
	#       sum += A[i*nk + k] * B[k*nj + j]
	#     E[i*nj + j] = sum

	# i loop
	mov	rax, 0
.L_i_loop_1:
	cmp	rax, r12
	je	.L_i_done_1
	# j loop
	mov	rbx, 0
.L_j_loop_1:
	cmp	rbx, r13
	je	.L_j_done_1
	# k loop with sum in xmm0
	vpxorpd	xmm0, xmm0, xmm0
	mov	rcx, 0
	# Pointers for A row i and B column j
	# A[i*nk + k]: base = r10? No, A is in rax. Let's use separate registers.
	# Let me use rdx for pointer into A, r8 for pointer into B.
	# Actually, let me use r10 as temporary base for A row, r11 for B.

	# A row i starts at A + i * nk * 8
	# B column j: element B[k*nj + j] for k=0..nk-1
	# This is strided access in B.

	# For the inner loop, I'll do:
	# a_ptr = A + i*nk*8
	# b_ptr = B + j*8
	# for k=0..nk-1:
	#   sum += *(a_ptr + k*8) * *(b_ptr + k*nj*8)
	#   b_ptr += nj*8

	# Compute offsets
	# a_ptr = rax + rax*i*nk
	# But rax is A. Let me use a different register for the loop index.
	# I'll reorganize: use rsi for i, rdi for j, rdx for k temporarily, but I need to save/restore.

	# Let me use a cleaner register allocation:
	# r12 = ni, r13 = nj, r14 = nk, r15 = nl, r11 = nm
	# r10 = E, rax = A, rbx = B, rcx = F, rdx = C, r8 = D, r9 = G
	# I'll use rsi, rdi, rdx as loop counters and save/restore them, or use stack.

	# Actually, let me just use simple scalar loops with careful register management.
	# Since we need to be generic, let me use the following approach:
	# For each (i,j) in E:
	#   xmm0 = 0
	#   for k in 0..nk-1:
	#     xmm1 = A[i*nk+k]
	#     xmm2 = B[k*nj+j]
	#     mulpd xmm0, xmm0, xmm1  # No, mulpd multiplies element-wise, but we have scalars here effectively
	# Actually, for a single element, I should use vmulsd.

	# Let me redo with vmulsd and vaddsd.

	# i loop
	mov	rsi, 0
.L_i_loop:
	cmp	rsi, r12
	je	.L_i_done
	# j loop
	mov	rdi, 0
.L_j_loop:
	cmp	rdi, r13
	je	.L_j_done
	vpxorpd	xmm0, xmm0, xmm0
	# k loop
	mov	rdx, 0
.L_k_loop:
	cmp	rdx, r14
	je	.L_k_done
	# A[i*nk + k]
	# index = rsi*r14 + rdx
	mov	r8, rsi
	imul	r8, r14
	add	r8, rdx
	shl	r8, 3       # * 8 for bytes
	add	r8, rax     # rax = A
	vmovsd	xmm1, [r8]
	# B[k*nj + j]
	# index = rdx*r13 + rdi
	mov	r8, rdx
	imul	r8, r13
	add	r8, rdi
	shl	r8, 3
	add	r8, rbx     # rbx = B
	vmovsd	xmm2, [r8]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	rdx
	jmp	.L_k_loop
.L_k_done:
	# Store to E[i*nj + j]
	mov	r8, rsi
	imul	r8, r13
	add	r8, rdi
	shl	r8, 3
	add	r8, r10     # r10 = E
	vmovsd	[r8], xmm0
	inc	rdi
	jmp	.L_j_loop
.L_j_done:
	inc	rsi
	jmp	.L_i_loop
.L_i_done:

	# --- Part 2: F = C * D ---
	# C is nj x nm, D is nm x nl, F is nj x nl
	# F[i][j] = sum_k C[i][k] * D[k][j]

	mov	rsi, 0
.L_i_loop_2:
	cmp	rsi, r13
	je	.L_i_done_2
	mov	rdi, 0
.L_j_loop_2:
	cmp	rdi, r15
	je	.L_j_done_2
	vpxorpd	xmm0, xmm0, xmm0
	mov	rdx, 0
.L_k_loop_2:
	cmp	rdx, r11
	je	.L_k_done_2
	# C[i*nm + k]
	mov	r8, rsi
	imul	r8, r11
	add	r8, rdx
	shl	r8, 3
	add	r8, rdx     # rdx = C
	vmovsd	xmm1, [r8]
	# D[k*nl + j]
	mov	r8, rdx
	imul	r8, r15
	add	r8, rdi
	shl	r8, 3
	add	r8, r8      # r8 = D  -- wait, r8 was just used
	# Let me use r11? No, r11 = nm. Let me use a different register.
	# I'll use rcx temporarily but rcx = F. Let me use r10? No, r10 = E.
	# Let me use the stack or just recompute.

	# Actually, let me use a temporary register. I'll use r11 but save/restore nm.
	# Or better, let me use a different approach with separate pointer registers.

	# For C[i*nm + k]:
	#   offset = (rsi * r11 + rdx) * 8
	# For D[k*nl + j]:
	#   offset = (rdx * r15 + rdi) * 8

	# Let me redo the inner loop more carefully:
	# I'll compute the two indices and load.

	# C element
	mov	r8, rsi
	imul	r8, r11     # r11 = nm
	add	r8, rdx
	shl	r8, 3
	add	r8, rdx     # rdx = C
	vmovsd	xmm1, [r8]

	# D element - need a different register
	# Let me use r11 temporarily by saving nm
	# Actually, let me just use another approach.
	# I'll use the fact that I can compute with multiple instructions.

	# Let me restart this part with cleaner register usage.
	# I'll save some values on stack if needed.

	# For now, let me just be explicit:
	# C[i*nm + k] where i=rsi, k=rdx, nm=r11, C=rdx(original C ptr)
	# D[k*nl + j] where k=rdx, j=rdi, nl=r15, D=r8(original D ptr)

	# I'm getting confused with register overwrites. Let me restructure.
	# Let me use rax for A, rbx for B, rcx for C, rdx for D, r8 for E, r9 for F, r10 for G
	# And r11-r15 for dimensions, rsi for i, rdi for j, rdx for k -- but rdx conflicts with D.
	# Let me use r12 for ni, r13 for nj, r14 for nk, r15 for nl, r11 for nm
	# And use separate registers for pointers.

	# I think the cleanest way is to use the following register allocation:
	# r12 = ni
	# r13 = nj
	# r14 = nk
	# r15 = nl
	# r11 = nm
	# rsi = i (loop var)
	# rdi = j (loop var)
	# rdx = k (loop var)
	# r8  = pointer to A
	# r9  = pointer to B
	# r10 = pointer to C
	# r11 = pointer to D -- conflict with nm!
	#
	# Let me use:
	# r12 = ni, r13 = nj, r14 = nk, r15 = nl, r11 = nm
	# r8 = A_ptr, r9 = B_ptr, r10 = C_ptr, rax = D_ptr, rbx = E_ptr, rcx = F_ptr, rdx = G_ptr
	# rsi = i, rdi = j, rdx... conflict.
	#
	# OK let me just use stack-allocated temporaries or be very careful.
	#
	# Let me restart the whole thing with a clear register plan:
	#
	# Saved on entry: rbp, rbx, r12, r13, r14, r15
	#
	# I'll assign:
	# r12 = ni
	# r13 = nj
	# r14 = nk
	# r15 = nl
	# r11 = nm
	# r8  = A
	# r9  = B
	# r10 = C
	# rax = D
	# rbx = E
	# rcx = F
	# rdx = G
	# rsi = i loop
	# rdi = j loop
	# rdx conflicts with G. Let me use r14? No, r14 = nk.
	# Let me use a different register for k. I'll use r10? No, r10 = C.
	#
	# I think I need to use the stack for some temporaries, or use a register that I can free up.
	# Let me use r10 for k in the inner loop, and save/restore C pointer.
	# Actually, let me just use a simpler approach: use indexed addressing and compute offsets on the fly,
	# using rsi, rdi for i, j, and use a register like r10 for k, saving other things as needed.
	#
	# You know what, let me just write it out carefully, using rsi=i, rdi=j, and for k I'll use
	# a register that I can sacrifice in the inner loop, like r10, and save/restore as needed.
	#
	# Let me start over with a clean implementation.

	# Clean restart:
	# I'll pop everything and redo.

	# Actually, let me just carefully write the three loops with explicit register usage.

	# Let me use:
	# r12 = ni, r13 = nj, r14 = nk, r15 = nl, r11 = nm
	# r8 = A, r9 = B, r10 = C, rax = D, rbx = E, rcx = F, rdx = G
	# For loops: rsi = i, rdi = j, and for k I'll use a temporary register.
	# I'll use r10 for k in the first two parts (saving/restoring C as needed),
	# and for the third part I'll use a different register.

	# Part 1: E = A * B
	# E[i][j] = sum_k A[i][k] * B[k][j]
	# A: ni x nk, B: nk x nj, E: ni x nj
	# A[i][k] = *(A + i*nk + k)
	# B[k][j] = *(B + k*nj + j)
	# E[i][j] = *(E + i*nj + j)

	mov	rsi, 0
.L_p1_i:
	cmp	rsi, r12
	je	.L_p1_i_done
	mov	rdi, 0
.L_p1_j:
	cmp	rdi, r13
	je	.L_p1_j_done
	vpxorpd	xmm0, xmm0, xmm0
	mov	r10, 0
.L_p1_k:
	cmp	r10, r14
	je	.L_p1_k_done
	# A[i*nk + k]
	mov	r11, rsi       # temp: save nm? No, r11 = nm. Let me use a different reg.
	# I need to compute i*nk + k. Let me use rax? No, rax = D.
	# Let me use the stack or a different register. I'll use r11 temporarily and restore.
	# Actually, r11 is nm which I don't need in part 1. Let me just use it.
	mov	r11, rsi
	imul	r11, r14
	add	r11, r10
	shl	r11, 3
	add	r11, r8       # r8 = A
	vmovsd	xmm1, [r11]
	# B[k*nj + j]
	mov	r11, r10
	imul	r11, r13
	add	r11, rdi
	shl	r11, 3
	add	r11, r9       # r9 = B
	vmovsd	xmm2, [r11]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	r10
	jmp	.L_p1_k
.L_p1_k_done:
	# E[i*nj + j]
	mov	r11, rsi
	imul	r11, r13
	add	r11, rdi
	shl	r11, 3
	add	r11, rbx      # rbx = E
	vmovsd	[r11], xmm0
	inc	rdi
	jmp	.L_p1_j
.L_p1_j_done:
	inc	rsi
	jmp	.L_p1_i
.L_p1_i_done:

	# Part 2: F = C * D
	# F[i][j] = sum_k C[i][k] * D[k][j]
	# C: nj x nm, D: nm x nl, F: nj x nl
	# C[i][k] = *(C + i*nm + k)
	# D[k][j] = *(D + k*nl + j)
	# F[i][j] = *(F + i*nl + j)

	mov	rsi, 0
.L_p2_i:
	cmp	rsi, r13
	je	.L_p2_i_done
	mov	rdi, 0
.L_p2_j:
	cmp	rdi, r15
	je	.L_p2_j_done
	vpxorpd	xmm0, xmm0, xmm0
	mov	r10, 0
.L_p2_k:
	cmp	r10, r11     # r11 = nm
	je	.L_p2_k_done
	# C[i*nm + k]
	mov	r14, rsi       # temp: use r14 (nk) which we don't need here
	imul	r14, r11
	add	r14, r10
	shl	r14, 3
	add	r14, r10      # wait, r10 = C? No, r10 is k loop var now.
	# I messed up. Let me be more careful.
	# r10 = k
	# C pointer is in... I lost track. Let me reassign.

	# OK this is getting messy. Let me use a completely different approach.
	# I'll use the following registers consistently:
	# r12 = ni, r13 = nj, r14 = nk, r15 = nl, r11 = nm
	# r8 = A, r9 = B, r10 = C, rax = D, rbx = E, rcx = F, rdx = G
	# For loop variables, I'll use:
	#   i: rsi
	#   j: rdi
	#   k: I'll compute inline using imul and use a temporary register that I save/restore
	#      or just use r10 for k and save the pointer when needed.

	# For Part 2:
	# k loop variable: I'll use r10, and save the C pointer in r11 (temporarily overwriting nm)
	# No, that's bad. Let me use a different strategy.

	# Let me just use scalar code with explicit index computation, using a few registers
	# and being very explicit about what's in what.

	# Part 2, redone:
	# i in [0, nj), j in [0, nl), k in [0, nm)
	# C is at r10, D is at rax, F is at rcx
	# nm = r11, nl = r15, nj = r13

	mov	rsi, 0
.L_p2_i2:
	cmp	rsi, r13
	je	.L_p2_i2_done
	mov	rdi, 0
.L_p2_j2:
	cmp	rdi, r15
	je	.L_p2_j2_done
	vpxorpd	xmm0, xmm0, xmm0
	# k loop
	mov	r10, 0
.L_p2_k2:
	cmp	r10, r11
	je	.L_p2_k2_done
	# C[i*nm + k]
	# i = rsi, nm = r11, k = r10
	# index = rsi * r11 + r10
	mov	r14, rsi       # r14 was nk, not needed now
	imul	r14, r11
	add	r14, r10
	shl	r14, 3
	add	r14, r10      # WAIT. r10 = C pointer? No!
	# I set r10 = k. But C pointer was in r10. I need to reassign.
	#
	# OK I'm going in circles. Let me just use the following:
	# Keep pointers in dedicated registers:
	# A_ptr = r8
	# B_ptr = r9
	# C_ptr = r10
	# D_ptr = rax
	# E_ptr = rbx
	# F_ptr = rcx
	# G_ptr = rdx
	# And for the k loop, I'll use r11 as a temporary, saving nm to the stack.
	# Or better, I'll use a register that's free. Let me check what's free:
	# rsi = i, rdi = j, and I need one for k.
	# I can use r14 (nk) or r15 (nl) temporarily, or use the stack.
	# Let me just use r14 for k in Part 2 (saving nk if needed, but we're done with Part 1).
	# In Part 2, we need nj=r13, nl=r15, nm=r11.
	# So r14 (nk) is free. Let me use r14 for k.

	# Actually, at this point in Part 2, I haven't started yet in this "redone" version.
	# Let me just start Part 2 fresh with clear register usage.

	# Part 2:
	# rsi = i, rdi = j, r14 = k
	# nj = r13, nl = r15, nm = r11
	# C_ptr = r10, D_ptr = rax, F_ptr = rcx

	# But I already entered .L_p2_i etc. Let me just abort and rewrite the whole file cleanly.

	# I'll pop everything and start fresh with a clean implementation.

	# Let me pop the registers and redo.
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	# Note: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 are caller-saved, so I don't need to pop them.
	ret

	# I'll restart the file from scratch.

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
