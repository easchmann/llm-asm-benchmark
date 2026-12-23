	.section .text
	.globl mm3
	.type mm3, @function

mm3:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	rax
	push	rcx

	# Prologue: save registers
	# Stack frame (rbp-relative):
	# [rbp+8]  = return address
	# [rbp+0]  = saved rbp
	# [rbp-8]  = saved rbx
	# [rbp-16] = saved r12
	# [rbp-24] = saved r13
	# [rbp-32] = saved r14
	# [rbp-40] = saved r15
	# [rbp-48] = saved rax
	# [rbp-56] = saved rcx (original nl)

	# Save original rcx (nl)
	mov	rcx, [rbp-56]    # save nl to stack

	# Load arguments
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl (but rcx was saved), r8=nm
	# r9=E, [rbp+8+8]=A, [rbp+8+16]=B, [rbp+8+24]=C, [rbp+8+32]=D, [rbp+8+40]=F, [rbp+8+48]=G
	# Wait, the original stack had args at [rsp+8], etc. After pushes, offsets change.

	# Let me use a cleaner approach. At function entry:
	# rsp = original rsp
	# [rsp+0] = return addr
	# [rsp+8] = A
	# [rsp+16] = B
	# [rsp+24] = C
	# [rsp+32] = D
	# [rsp+40] = F
	# [rsp+48] = G

	# After: push rbp (rsp-=8), mov rbp,rsp
	# Then push rbx (rsp-=8), push r12 (rsp-=8), push r13 (rsp-=8),
	# push r14 (rsp-=8), push r15 (rsp-=8), push rax (rsp-=8), push rcx (rsp-=8)
	# Total pushed after rbp: 7 pushes = 56 bytes

	# So [rbp-8]=rbx, [rbp-16]=r12, [rbp-24]=r13, [rbp-32]=r14,
	# [rbp-40]=r15, [rbp-48]=rax, [rbp-56]=rcx
	# The original args: [rbp-64]=A, [rbp-72]=B, [rbp-80]=C,
	# [rbp-88]=D, [rbp-96]=F, [rbp-104]=G

	# Wait, let me recount. At entry, rsp points to return addr.
	# push rbp: rsp = rsp-8, [rsp]=old rbp. Now rbp = rsp.
	# So [rbp]=old rbp, [rbp+8]=return addr, [rbp+16]=A, [rbp+24]=B,
	# [rbp+32]=C, [rbp+40]=D, [rbp+48]=F, [rbp+56]=G

	# Then push rbx: [rbp-8]=rbx
	# push r12: [rbp-16]=r12
	# push r13: [rbp-24]=r13
	# push r14: [rbp-32]=r14
	# push r15: [rbp-40]=r15
	# push rax: [rbp-48]=rax
	# push rcx: [rbp-56]=rcx (nl)

	# So args: [rbp+16]=A, [rbp+24]=B, [rbp+32]=C, [rbp+40]=D,
	# [rbp+48]=F, [rbp+56]=G

	# Load pointers
	mov	r12, [rbp+16]   # A
	mov	r13, [rbp+24]   # B
	mov	r14, [rbp+32]   # C
	mov	r15, [rbp+40]   # D
	mov	rbx, [rbp+48]   # F
	mov	r11, [rbp+56]   # G

	# r9 = E
	# Sizes: rdi=ni, rsi=nj, rdx=nk, r8=nm
	# nl = [rbp-56] (saved rcx)

	# We need nl for the loops. Let's keep it in a register.
	# Use r10 for nl temporarily? No, r10 will be used for loop counters.
	# Let's just reload nl from [rbp-56] when needed, or save it.
	# Actually, let me use a different register. I'll save nl to r10 at the start of F computation.

	# ===== Step 1: E = A * B =====
	# A: ni x nk, B: nk x nj, E: ni x nj
	# E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

	mov	r10, $0         # i
.L1i:
	cmp	r10, rdi
	jge	.L1done
	mov	r10, r10        # keep i
	mov	r11, $0         # j
.L1j:
	cmp	r11, rsi
	jge	.L1jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	rax, $0         # k
.L1k:
	cmp	rax, rdx
	jge	.L1kdone
	# A[i][k] = A + i*nk + k
	mov	rcx, r10
	imul	rcx, rdx
	add	rcx, rax
	movsd	%xmm1, [r12 + rcx*8]
	# B[k][j] = B + k*nj + j
	mov	rcx, rax
	imul	rcx, rsi
	add	rcx, r11
	movsd	%xmm2, [r13 + rcx*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	inc	rax
	jmp	.L1k
.L1kdone:
	# E[i][j] = E + i*nj + j
	mov	rcx, r10
	imul	rcx, rsi
	add	rcx, r11
	movsd	[r9 + rcx*8], %xmm0
	inc	r11
	jmp	.L1j
.L1jdone:
	inc	r10
	jmp	.L1i
.L1done:

	# ===== Step 2: F = C * D =====
	# C: nj x nm, D: nm x nl, F: nj x nl
	# F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
	# nl = [rbp-56]

	mov	r10, $0         # i (0 to nj-1)
.L2i:
	cmp	r10, rsi
	jge	.L2done
	mov	r11, $0         # j (0 to nl-1)
	mov	rcx, [rbp-56]  # nl
.L2j:
	cmp	r11, rcx
	jge	.L2jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	rax, $0         # k
.L2k:
	cmp	rax, r8
	jge	.L2kdone
	# C[i][k] = C + i*nm + k
	mov	r12, r10
	imul	r12, r8
	add	r12, rax
	movsd	%xmm1, [r14 + r12*8]
	# D[k][j] = D + k*nl + j
	mov	r12, rax
	imul	r12, rcx
	add	r12, r11
	movsd	%xmm2, [r15 + r12*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	inc	rax
	jmp	.L2k
.L2kdone:
	# F[i][j] = F + i*nl + j
	mov	r12, r10
	imul	r12, rcx
	add	r12, r11
	movsd	[rbx + r12*8], %xmm0
	inc	r11
	jmp	.L2j
.L2jdone:
	inc	r10
	jmp	.L2i
.L2done:

	# ===== Step 3: G = E * F =====
	# E: ni x nj, F: nj x nl, G: ni x nl
	# G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
	# nl = [rbp-56]

	mov	r10, $0         # i (0 to ni-1)
.L3i:
	cmp	r10, rdi
	jge	.L3done
	mov	r11, $0         # j (0 to nl-1)
	mov	rcx, [rbp-56]  # nl
.L3j:
	cmp	r11, rcx
	jge	.L3jdone
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	rax, $0         # k
.L3k:
	cmp	rax, rsi
	jge	.L3kdone
	# E[i][k] = E + i*nj + k
	mov	r12, r10
	imul	r12, rsi
	add	r12, rax
	movsd	%xmm1, [r9 + r12*8]
	# F[k][j] = F + k*nl + j
	mov	r12, rax
	imul	r12, rcx
	add	r12, r11
	movsd	%xmm2, [rbx + r12*8]
	mulsd	%xmm1, %xmm2
	addsd	%xmm0, %xmm1
	inc	rax
	jmp	.L3k
.L3kdone:
	# G[i][j] = G + i*nl + j
	mov	r12, r10
	imul	r12, rcx
	add	r12, r11
	movsd	[r11 + r12*8], %xmm0
	inc	r11
	jmp	.L3j
.L3jdone:
	inc	r10
	jmp	.L3i
.L3done:

	# Epilogue
	pop	rcx
	pop	rax
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret
	.size mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
