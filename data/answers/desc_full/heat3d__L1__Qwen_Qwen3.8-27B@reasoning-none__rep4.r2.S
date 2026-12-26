	.globl	heat3d
	.text
	.p2align	4
heat3d:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	lea	rbp, [rsp]
	sub	rsp, 32

	# Args: rdi=tsteps, rsi=n, rdx=A, rcx=B
	mov	r12, rdi      # tsteps
	mov	r13, rsi      # n
	mov	r14, rdx      # A
	mov	r15, rcx      # B

	# n^2
	mov	rax, r13
	mul	rax, r13
	mov	rbx, rax      # rbx = n^2

	# Load 0.125
	movsd	xmm0, .LC0

.Ltstep:
	# Pass 1: B from A
	mov	r8, 1
.Lp1i:
	cmp	r8, r13
	ja	.Lp1done

	mov	rax, r8
	imul	rax, rbx
	mov	rcx, rax      # base_i

	mov	r9, 1
.Lp1j:
	cmp	r9, r13
	ja	.Lp1ni

	mov	rax, rcx
	mov	rdx, r9
	imul	rdx, r13
	add	rax, rdx
	mov	r11, rax      # base_ij

	mov	r10, 1
.Lp1k:
	cmp	r10, r13
	ja	.Lp1nj

	lea	rax, [r11+r10]

	movsd	xmm1, [r14,rax]
	movsd	xmm2, [r14,rax,rbx]
	movsd	xmm3, [r14,rax,-rbx]
	movsd	xmm4, [r14,rax,r13]
	movsd	xmm5, [r14,rax,-r13]
	movsd	xmm6, [r14,rax,1]
	movsd	xmm7, [r14,rax,-1]

	movsd	xmm8, xmm1
	addsd	xmm8, xmm1

	movsd	xmm9, xmm2
	subsd	xmm9, xmm8
	addsd	xmm9, xmm3

	movsd	xmm10, xmm4
	subsd	xmm10, xmm8
	addsd	xmm10, xmm5

	movsd	xmm11, xmm6
	subsd	xmm11, xmm8
	addsd	xmm11, xmm7

	addsd	xmm9, xmm10
	addsd	xmm9, xmm11
	mulsd	xmm9, xmm0
	addsd	xmm9, xmm1
	movsd	[r15,rax], xmm9

	inc	r10
	jmp	.Lp1k

.Lp1nj:
	inc	r9
	jmp	.Lp1j

.Lp1ni:
	inc	r8
	jmp	.Lp1i

.Lp1done:
	# Pass 2: A from B
	mov	r8, 1
.Lp2i:
	cmp	r8, r13
	ja	.Lp2done

	mov	rax, r8
	imul	rax, rbx
	mov	rcx, rax

	mov	r9, 1
.Lp2j:
	cmp	r9, r13
	ja	.Lp2ni

	mov	rax, rcx
	mov	rdx, r9
	imul	rdx, r13
	add	rax, rdx
	mov	r11, rax

	mov	r10, 1
.Lp2k:
	cmp	r10, r13
	ja	.Lp2nj

	lea	rax, [r11+r10]

	movsd	xmm1, [r15,rax]
	movsd	xmm2, [r15,rax,rbx]
	movsd	xmm3, [r15,rax,-rbx]
	movsd	xmm4, [r15,rax,r13]
	movsd	xmm5, [r15,rax,-r13]
	movsd	xmm6, [r15,rax,1]
	movsd	xmm7, [r15,rax,-1]

	movsd	xmm8, xmm1
	addsd	xmm8, xmm1

	movsd	xmm9, xmm2
	subsd	xmm9, xmm8
	addsd	xmm9, xmm3

	movsd	xmm10, xmm4
	subsd	xmm10, xmm8
	addsd	xmm10, xmm5

	movsd	xmm11, xmm6
	subsd	xmm11, xmm8
	addsd	xmm11, xmm7

	addsd	xmm9, xmm10
	addsd	xmm9, xmm11
	mulsd	xmm9, xmm0
	addsd	xmm9, xmm1
	movsd	[r14,rax], xmm9

	inc	r10
	jmp	.Lp2k

.Lp2nj:
	inc	r9
	jmp	.Lp2j

.Lp2ni:
	inc	r8
	jmp	.Lp2i

.Lp2done:
	dec	r12
	jg	.Ltstep

	add	rsp, 32
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.section	.rodata
	.p2align	3
.LC0:
	.long	0x00000000
	.long	0x3F800000
