	.text
	.globl mm3
mm3:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# Prologue: reserve aligned local area for the push of up to 5 regs + rbp
	sub	rsp, 8

	# Spill arguments we cannot keep in registers across the phases.
	mov	[rbp-8],  rdi		# ni
	mov	[rbp-16], rsi		# nj
	mov	[rbp-24], rdx		# nk
	mov	[rbp-32], rcx		# nl
	mov	[rbp-40], r8		# nm
	mov	[rbp-48], r9		# E

	# Frequently reused dimensions into callee-saved registers.
	mov	r12, [rbp-8]		# ni
	mov	r13, [rbp-16]		# nj
	mov	r14, [rbp-24]		# nk
	mov	r15, [rbp-32]		# nl

	# ---------------------------------------------------------------
	# Phase 1:  E = A * B      (ni x nk) * (nk x nj) -> (ni x nj)
	# ---------------------------------------------------------------
	mov	rcx, [rbp+16]		# A
	mov	rbx, [rbp+24]		# B
	mov	r8,  [rbp-48]		# E

	xor	r9, r9			# i
.e_i:
	cmp	r9, r12
	jge	.e_done
	xor	r10, r10		# j
.e_j:
	cmp	r10, r13
	jge	.e_in
	vpxor	xmm0, xmm0, xmm0
	xor	rax, rax		# k
.e_k:
	cmp	rax, r14
	jge	.e_jn
	mov	rdx, r9
	imul	rdx, r14
	add	rdx, rax
	vmovsd	xmm1, [rcx + rdx*8]	# A[i,k]
	mov	rdx, rax
	imul	rdx, r13
	add	rdx, r10
	vmovsd	xmm2, [rbx + rdx*8]	# B[k,j]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	rax
	jmp	.e_k
.e_jn:
	mov	rdx, r9
	imul	rdx, r13
	add	rdx, r10
	vmovsd	[r8 + rdx*8], xmm0	# E[i,j]
	inc	r10
	jmp	.e_j
.e_in:
	inc	r9
	jmp	.e_i
.e_done:

	# ---------------------------------------------------------------
	# Phase 2:  F = C * D      (nj x nm) * (nm x nl) -> (nj x nl)
	# ---------------------------------------------------------------
	mov	rcx, [rbp+40]		# C
	mov	rbx, [rbp+48]		# D
	mov	r8,  [rbp+32]		# F
	mov	r14, [rbp-40]		# nm

	xor	r9, r9			# j
.f_j:
	cmp	r9, r13
	jge	.f_done
	xor	r10, r10		# l
.f_l:
	cmp	r10, r15
	jge	.f_jn
	vpxor	xmm0, xmm0, xmm0
	xor	rax, rax		# m
.f_m:
	cmp	rax, r14
	jge	.f_ln
	mov	rdx, r9
	imul	rdx, r14
	add	rdx, rax
	vmovsd	xmm1, [rcx + rdx*8]	# C[j,m]
	mov	rdx, rax
	imul	rdx, r15
	add	rdx, r10
	vmovsd	xmm2, [rbx + rdx*8]	# D[m,l]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	rax
	jmp	.f_m
.f_ln:
	mov	rdx, r9
	imul	rdx, r15
	add	rdx, r10
	vmovsd	[r8 + rdx*8], xmm0	# F[j,l]
	inc	r10
	jmp	.f_l
.f_jn:
	inc	r9
	jmp	.f_j
.f_done:

	# ---------------------------------------------------------------
	# Phase 3:  G = E * F      (ni x nj) * (nj x nl) -> (ni x nl)
	# ---------------------------------------------------------------
	mov	rcx, [rbp-48]		# E
	mov	rbx, [rbp+32]		# F
	mov	r8,  [rbp+56]		# G

	xor	r9, r9			# i
.g_i:
	cmp	r9, r12
	jge	.g_done
	xor	r10, r10		# l
.g_l:
	cmp	r10, r15
	jge	.g_in
	vpxor	xmm0, xmm0, xmm0
	xor	rax, rax		# j
.g_j:
	cmp	rax, r13
	jge	.g_ln
	mov	rdx, r9
	imul	rdx, r13
	add	rdx, rax
	vmovsd	xmm1, [rcx + rdx*8]	# E[i,j]
	mov	rdx, rax
	imul	rdx, r15
	add	rdx, r10
	vmovsd	xmm2, [rbx + rdx*8]	# F[j,l]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm1
	inc	rax
	jmp	.g_j
.g_ln:
	mov	rdx, r9
	imul	rdx, r15
	add	rdx, r10
	vmovsd	[r8 + rdx*8], xmm0	# G[i,l]
	inc	r10
	jmp	.g_l
.g_in:
	inc	r9
	jmp	.g_i
.g_done:

	add	rsp, 8
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret
