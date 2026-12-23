	.globl gemver
	.text
	.type gemver, @function
	.section .note.GNU-stack, "", @progbits

gemver:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	sub	rsp, 8

	# Save arguments
	# rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# [rbp+16]=v2, [rbp+24]=w, [rbp+32]=x, [rbp+40]=y, [rbp+48]=z
	# xmm0=alpha, xmm1=beta
	mov	r12, [rbp+16]
	mov	r13, [rbp+24]
	mov	r14, [rbp+32]
	mov	r15, [rbp+40]
	mov	rbx, [rbp+48]
	mov	rax, rdi

	# ===== STEP 1: A += u1*v1^T + u2*v2^T =====
	xor	r9, r9
.Ls1_i:
	cmp	r9, rax
	jge	.Ls1_done

	movsd	xmm2, [rdx + r9*8]
	movsd	xmm3, [r8 + r9*8]
	movddup	ymm2, xmm2
	movddup	ymm3, xmm3

	mov	r10, r9
	imul	r10, rax
	shl	r10, 3
	lea	r10, [rsi + r10]

	xor	r11, r11
.Ls1_j:
	lea	rdi, [r11 + 8]
	cmp	rdi, rax
	jg	.Ls1_j_tail

	vmovupd	ymm4, [rcx + r11*8]
	vmovupd	ymm5, [r12 + r11*8]
	vmulpd	ymm4, ymm4, ymm2
	vmulpd	ymm5, ymm5, ymm3
	vaddpd	ymm4, ymm4, ymm5
	vaddpd	ymm4, [r10 + r11*8], ymm4
	vmovupd	[r10 + r11*8], ymm4

	add	r11, 8
	jmp	.Ls1_j

.Ls1_j_tail:
	cmp	r11, rax
	jge	.Ls1_i_next
	movsd	xmm4, [rcx + r11*8]
	movsd	xmm5, [r12 + r11*8]
	mulsd	xmm4, xmm2
	mulsd	xmm5, xmm3
	addsd	xmm4, xmm5
	addsd	[r10 + r11*8], xmm4
	add	r11, 1
	jmp	.Ls1_j_tail

.Ls1_i_next:
	inc	r9
	jmp	.Ls1_i
.Ls1_done:

	# ===== STEP 2: x[i] += beta*(A^T*y)[i] + z[i] =====
	xor	r9, r9
.Ls2_i:
	cmp	r9, rax
	jge	.Ls2_done

	xorpd	xmm4, xmm4
	xor	r11, r11
.Ls2_j:
	cmp	r11, rax
	jge	.Ls2_j_done

	mov	r10, r11
	imul	r10, rax
	add	r10, r9
	shl	r10, 3
	movsd	xmm5, [rsi + r10]
	mulsd	xmm5, [r15 + r11*8]
	addsd	xmm4, xmm5

	add	r11, 1
	jmp	.Ls2_j

.Ls2_j_done:
	mulsd	xmm4, xmm1
	addsd	xmm4, [rbx + r9*8]
	addsd	[r14 + r9*8], xmm4

	inc	r9
	jmp	.Ls2_i
.Ls2_done:

	# ===== STEP 3: w[i] += alpha*(A*x)[i] =====
	xor	r9, r9
.Ls3_i:
	cmp	r9, rax
	jge	.Ls3_done

	xorpd	xmm4, xmm4
	mov	r10, r9
	imul	r10, rax
	shl	r10, 3
	lea	r10, [rsi + r10]

	xor	r11, r11
.Ls3_j:
	cmp	r11, rax
	jge	.Ls3_j_done

	movsd	xmm5, [r10 + r11*8]
	mulsd	xmm5, [r14 + r11*8]
	addsd	xmm4, xmm5

	add	r11, 1
	jmp	.Ls3_j

.Ls3_j_done:
	mulsd	xmm4, xmm0
	addsd	[r13 + r9*8], xmm4

	inc	r9
	jmp	.Ls3_i
.Ls3_done:

	# Epilogue
	add	rsp, 8
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

.size gemver, .-gemver
