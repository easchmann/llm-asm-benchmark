	.text
	.globl mm3
	.type mm3, @function
mm3:
	push	rbp
	mov	rbp, rsp
	push	r12
	push	r13
	push	r14
	push	r15
	push	rbx
	push	r11
	push	r10
	sub	rsp, 16

	mov	r10, [rbp+56]		# A
	mov	r11, [rbp+64]		# B
	mov	r12, [rbp+72]		# F
	mov	r13, [rbp+80]		# C
	mov	r14, [rbp+88]		# D
	mov	r15, [rbp+96]		# G
	mov	[rsp+0], rcx		# save nl
	mov	[rsp+8], r8		# save nm
	# rdi=ni, rsi=nj, rdx=nk, r9=E

	movapd	xmm15, [Lzero]

	# Phase 1: E = A * B
	mov	rax, 0
.Lp1_i_test:
	cmp	rax, rdi
	jge	.Lp1_done
	mov	rbx, 0
.Lp1_j_test:
	cmp	rbx, rsi
	jge	.Lp1_i_next
	mov	xmm0, xmm15
	mov	rcx, 0
.Lp1_k_test:
	cmp	rcx, rdx
	jge	.Lp1_store
	mov	r14, rax
	imul	r14, rdx
	add	r14, rcx
	shl	r14, 3
	movapd	xmm1, [r10 + r14]
	mov	r14, rcx
	imul	r14, esi
	add	r14, rbx
	shl	r14, 3
	movapd	xmm2, [r11 + r14]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	rcx
	jmp	.Lp1_k_test
.Lp1_store:
	mov	r14, rax
	imul	r14, esi
	add	r14, rbx
	shl	r14, 3
	movapd	[r9 + r14], xmm0
	inc	rbx
	jmp	.Lp1_j_test
.Lp1_i_next:
	inc	rax
	jmp	.Lp1_i_test
.Lp1_done:

	# Phase 2: F = C * D
	mov	rax, 0
.Lp2_i_test:
	cmp	rax, rsi
	jge	.Lp2_done
	mov	rbx, 0
.Lp2_j_test:
	cmp	rbx, [rsp+0]
	jge	.Lp2_i_next
	mov	xmm0, xmm15
	mov	rcx, 0
.Lp2_k_test:
	cmp	rcx, [rsp+8]
	jge	.Lp2_store
	mov	r11, rax
	mov	r15, [rsp+8]
	imul	r11, r15
	add	r11, rcx
	shl	r11, 3
	movapd	xmm1, [r13 + r11]
	mov	r10, rcx
	mov	r15, [rsp+0]
	imul	r10, r15
	add	r10, rbx
	shl	r10, 3
	movapd	xmm2, [r14 + r10]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	rcx
	jmp	.Lp2_k_test
.Lp2_store:
	mov	r11, rax
	mov	r15, [rsp+0]
	imul	r11, r15
	add	r11, rbx
	shl	r11, 3
	movapd	[r12 + r11], xmm0
	inc	rbx
	jmp	.Lp2_j_test
.Lp2_i_next:
	inc	rax
	jmp	.Lp2_i_test
.Lp2_done:

	# Phase 3: G = E * F
	mov	r15, [rbp+96]		# reload G
	mov	rax, 0
.Lp3_i_test:
	cmp	rax, rdi
	jge	.Lp3_done
	mov	rbx, 0
.Lp3_j_test:
	cmp	rbx, [rsp+0]
	jge	.Lp3_i_next
	mov	xmm0, xmm15
	mov	rcx, 0
.Lp3_k_test:
	cmp	rcx, rsi
	jge	.Lp3_store
	mov	r11, rax
	imul	r11, esi
	add	r11, rcx
	shl	r11, 3
	movapd	xmm1, [r9 + r11]
	mov	r10, rcx
	mov	r14, [rsp+0]
	imul	r10, r14
	add	r10, rbx
	shl	r10, 3
	movapd	xmm2, [r12 + r10]
	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	rcx
	jmp	.Lp3_k_test
.Lp3_store:
	mov	r11, rax
	mov	r14, [rsp+0]
	imul	r11, r14
	add	r11, rbx
	shl	r11, 3
	movapd	[r15 + r11], xmm0
	inc	rbx
	jmp	.Lp3_j_test
.Lp3_i_next:
	inc	rax
	jmp	.Lp3_i_test
.Lp3_done:

	add	rsp, 16
	pop	r10
	pop	r11
	pop	rbx
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbp
	ret

	.align 8
Lzero:
	.double 0.0
	.size mm3, .-mm3
