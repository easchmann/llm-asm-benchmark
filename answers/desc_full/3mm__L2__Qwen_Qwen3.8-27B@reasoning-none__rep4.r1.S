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

	# Args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# After 5 pushes (40 bytes) + rbp(8) + rsp adjust(48):
	# Original rbp is at [rbp-8] relative to new rsp... let me use rbp-relative.
	# 
	# After: push rbp; mov rbp,rsp; sub rsp,48; push rbx; push r12; push r13; push r14; push r15
	# 
	# rbp points to saved rbp.
	# Stack layout from rbp downward:
	# [rbp-8]  = 48 bytes of local space
	# [rbp-16] = rbx
	# [rbp-24] = r12
	# [rbp-32] = r13
	# [rbp-40] = r14
	# [rbp-48] = r15
	# [rbp+8]  = arg A (first stack arg after 6 args in regs)
	# [rbp+16] = arg B
	# [rbp+24] = arg F
	# [rbp+32] = arg C
	# [rbp+40] = arg D
	# [rbp+48] = arg G

	# Save values into local space
	mov	[rbp-8],  rdi       # ni
	mov	[rbp-16], rsi      # nj
	mov	[rbp-24], rdx      # nk
	mov	[rbp-32], rcx      # nl
	mov	[rbp-40], r8       # nm
	mov	[rbp-48], r9       # E
	mov	[rbp-56], [rbp+8]  # A
	mov	[rbp-64], [rbp+16] # B
	mov	[rbp-72], [rbp+24] # F
	mov	[rbp-80], [rbp+32] # C
	mov	[rbp-88], [rbp+40] # D
	mov	[rbp-96], [rbp+48] # G

	# E = A*B: ni x nk * nk x nj
	mov	rax, 0
.Lab_i:
	cmp	rax, [rbp-8]
	je	.Lab_end
	mov	rcx, 0
.Lab_j:
	cmp	rcx, [rbp-16]
	je	.Lab_in
	xorpd	xmm0, xmm0
	mov	rdx, 0
.Lab_k:
	cmp	rdx, [rbp-24]
	je	.Lab_ke
	# A[i][k] at A + (i*nk+k)*8
	mov	r8, [rbp-56]     # A ptr
	mov	r11, rax
	mov	r12, [rbp-24]
	imul	r11, r12
	add	r11, rdx
	shl	r11, 3
	movsd	xmm1, [r8 + r11]

	# B[k][j] at B + (k*nj+j)*8
	mov	r8, [rbp-64]     # B ptr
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
	# Store E[i*nj+j]
	mov	r8, [rbp-48]     # E ptr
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

	# F = C*D: nj x nm * nm x nl
	mov	rax, 0
.Lcd_i:
	cmp	rax, [rbp-16]
	je	.Lcd_end
	mov	rcx, 0
.Lcd_j:
	cmp	rcx, [rbp-32]
	je	.Lcd_in
	xorpd	xmm0, xmm0
	mov	rdx, 0
.Lcd_k:
	cmp	rdx, [rbp-40]
	je	.Lcd_ke
	# C[i][k] at C + (i*nm+k)*8
	mov	r8, [rbp-80]     # C ptr
	mov	r12, [rbp-40]    # nm
	mov	r11, rax
	imul	r11, r12
	add	r11, rdx
	shl	r11, 3
	movsd	xmm1, [r8 + r11]

	# D[k][j] at D + (k*nl+j)*8
	mov	r8, [rbp-88]     # D ptr
	mov	r12, [rbp-32]    # nl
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
	# Store F[i*nl+j]
	mov	r8, [rbp-72]     # F ptr
	mov	r12, [rbp-32]    # nl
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

	# G = E*F: ni x nj * nj x nl
	mov	rax, 0
.Lef_i:
	cmp	rax, [rbp-8]
	je	.Lef_end
	mov	rcx, 0
.Lef_j:
	cmp	rcx, [rbp-32]
	je	.Lef_in
	xorpd	xmm0, xmm0
	mov	rdx, 0
.Lef_k:
	cmp	rdx, [rbp-16]
	je	.Lef_ke
	# E[i][k] at E + (i*nj+k)*8
	mov	r8, [rbp-48]     # E ptr
	mov	r12, [rbp-16]    # nj
	mov	r11, rax
	imul	r11, r12
	add	r11, rdx
	shl	r11, 3
	movsd	xmm1, [r8 + r11]

	# F[k][j] at F + (k*nl+j)*8
	mov	r8, [rbp-72]     # F ptr
	mov	r12, [rbp-32]    # nl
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
	# Store G[i*nl+j]
	mov	r8, [rbp-96]     # G ptr
	mov	r12, [rbp-32]    # nl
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

	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	leave
	ret

	.size mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
