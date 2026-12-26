	.text
	.globl mm3
	.type mm3, @function

mm3:
	push	rbp
	mov	rbp, rsp
	sub	rsp, 48
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r11

	# Save arguments
	# Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# Stack args (after original rbp, which is at [rbp+8]):
	# [rbp+8]  = A (7th arg)
	# [rbp+16] = B (8th arg)
	# [rbp+24] = F (9th arg)
	# [rbp+32] = C (10th arg)
	# [rbp+40] = D (11th arg)
	# [rbp+48] = G (12th arg)

	# Local variables in [rbp-8] through [rbp-48] (6 regs * 8 = 48 bytes)
	mov	[rbp-8],  rdi        # ni
	mov	[rbp-16], rsi       # nj
	mov	[rbp-24], rdx       # nk
	mov	[rbp-32], rcx       # nl
	mov	[rbp-40], r8        # nm
	mov	[rbp-48], r9        # E
	mov	[rbp-56], [rbp+8]   # A
	mov	[rbp-64], [rbp+16]  # B
	mov	[rbp-72], [rbp+24]  # F
	mov	[rbp-80], [rbp+32]  # C
	mov	[rbp-88], [rbp+40]  # D
	mov	[rbp-96], [rbp+48]  # G

	# ============================================
	# E = A * B: (ni x nk) * (nk x nj)
	# ============================================
	mov	rax, 0
.Lab_i:
	cmp	rax, [rbp-8]       # i < ni ?
	je	.Lab_end
	mov	rcx, 0
.Lab_j:
	cmp	rcx, [rbp-16]      # j < nj ?
	je	.Lab_in
	xorpd	xmm0, xmm0
	mov	rdx, 0
.Lab_k:
	cmp	rdx, [rbp-24]      # k < nk ?
	je	.Lab_ke

	# A[i][k] = A + (i*nk + k) * 8
	mov	r8, [rbp-56]       # A ptr
	mov	r11, rax
	mov	r12, [rbp-24]
	imul	r11, r12
	add	r11, rdx
	shl	r11, 3
	movsd	xmm1, [r8 + r11]

	# B[k][j] = B + (k*nj + j) * 8
	mov	r8, [rbp-64]       # B ptr
	mov	r12, [rbp-16]
	mov	r11, rdx
	imul	r11, r12
	add	r11, rcx
	shl	r11, 3
	movsd	xmm2, [r8 + r11]

	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	rdx
	jmp	.Lab_k
.Lab_ke:
	# Store E[i*nj + j]
	mov	r8, [rbp-48]       # E ptr
	mov	r12, [rbp-16]
	mov	r11, rax
	imul	r11, r12
	add	r11, rcx
	shl	r11, 3
	movsd	[r8 + r11], xmm0
	inc	rcx
	jmp	.Lab_j
.Lab_in:
	inc	rax
	jmp	.Lab_i
.Lab_end:

	# ============================================
	# F = C * D: (nj x nm) * (nm x nl)
	# ============================================
	mov	rax, 0
.Lcd_i:
	cmp	rax, [rbp-16]      # i < nj ?
	je	.Lcd_end
	mov	rcx, 0
.Lcd_j:
	cmp	rcx, [rbp-32]      # j < nl ?
	je	.Lcd_in
	xorpd	xmm0, xmm0
	mov	rdx, 0
.Lcd_k:
	cmp	rdx, [rbp-40]      # k < nm ?
	je	.Lcd_ke

	# C[i][k] = C + (i*nm + k) * 8
	mov	r8, [rbp-80]       # C ptr
	mov	r12, [rbp-40]
	mov	r11, rax
	imul	r11, r12
	add	r11, rdx
	shl	r11, 3
	movsd	xmm1, [r8 + r11]

	# D[k][j] = D + (k*nl + j) * 8
	mov	r8, [rbp-88]       # D ptr
	mov	r12, [rbp-32]
	mov	r11, rdx
	imul	r11, r12
	add	r11, rcx
	shl	r11, 3
	movsd	xmm2, [r8 + r11]

	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	rdx
	jmp	.Lcd_k
.Lcd_ke:
	# Store F[i*nl + j]
	mov	r8, [rbp-72]       # F ptr
	mov	r12, [rbp-32]
	mov	r11, rax
	imul	r11, r12
	add	r11, rcx
	shl	r11, 3
	movsd	[r8 + r11], xmm0
	inc	rcx
	jmp	.Lcd_j
.Lcd_in:
	inc	rax
	jmp	.Lcd_i
.Lcd_end:

	# ============================================
	# G = E * F: (ni x nj) * (nj x nl)
	# ============================================
	mov	rax, 0
.Lef_i:
	cmp	rax, [rbp-8]       # i < ni ?
	je	.Lef_end
	mov	rcx, 0
.Lef_j:
	cmp	rcx, [rbp-32]      # j < nl ?
	je	.Lef_in
	xorpd	xmm0, xmm0
	mov	rdx, 0
.Lef_k:
	cmp	rdx, [rbp-16]      # k < nj ?
	je	.Lef_ke

	# E[i][k] = E + (i*nj + k) * 8
	mov	r8, [rbp-48]       # E ptr
	mov	r12, [rbp-16]
	mov	r11, rax
	imul	r11, r12
	add	r11, rdx
	shl	r11, 3
	movsd	xmm1, [r8 + r11]

	# F[k][j] = F + (k*nl + j) * 8
	mov	r8, [rbp-72]       # F ptr
	mov	r12, [rbp-32]
	mov	r11, rdx
	imul	r11, r12
	add	r11, rcx
	shl	r11, 3
	movsd	xmm2, [r8 + r11]

	mulsd	xmm1, xmm2
	addsd	xmm0, xmm1
	inc	rdx
	jmp	.Lef_k
.Lef_ke:
	# Store G[i*nl + j]
	mov	r8, [rbp-96]       # G ptr
	mov	r12, [rbp-32]
	mov	r11, rax
	imul	r11, r12
	add	r11, rcx
	shl	r11, 3
	movsd	[r8 + r11], xmm0
	inc	rcx
	jmp	.Lef_j
.Lef_in:
	inc	rax
	jmp	.Lef_i
.Lef_end:

	# Epilogue
	pop	r11
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	mov	rsp, rbp
	pop	rbp
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
