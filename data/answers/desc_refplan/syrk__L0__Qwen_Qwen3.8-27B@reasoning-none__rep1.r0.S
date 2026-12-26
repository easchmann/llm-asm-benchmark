	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	# args: n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx
	push	rbx

	# rbx = m & ~3
	mov	rbx, rsi
	and	rbx, -4

	# r9 = C (current row pointer)
	mov	r9, rdx
	# r8 = A (current row i pointer)
	mov	r8, rcx
	# r10 = A (current row j pointer)
	mov	r10, rcx

	# outer loop: i from 0 to n-1
	jmp	.Louter_test

.Louter_body:
	# For this row i, r9 points to C[i*n], r8 points to A[i*m]
	# inner loop: j from 0 to i
	mov	r11, 0		# j = 0
	mov	r10, rcx		# r10 = A (start of row j)
.Linner_test:
	cmp	r11, rdx		# j <= i ? (rdx = i)
	ja	.Linner_end

	# compute dot product d = sum_k A[i*m+k] * A[j*m+k]
	# r8 = row i of A, r10 = row j of A
	vxorps	ymm2, ymm2, ymm2
	mov	rax, 0		# k = 0
.Ldot_vec:
	cmp	rax, rbx		# k < m & ~3 ?
	jb	.Ldot_vec_body
.Ldot_vec_end:
	# scalar tail
.Ldot_tail:
	cmp	rax, rsi		# k < m ?
	jb	.Ldot_tail_body
.Ldot_tail_end:
	# reduce ymm2: sum the 4 lanes
	movdqa	ymm3, ymm2
	psrldq	ymm3, 8
	vaddps	ymm2, ymm2, ymm3
	psrldq	ymm3, 8
	vaddps	ymm2, ymm2, ymm3
	# now ymm2[0] has the sum of the vector part
	# add scalar tail part
	# extract scalar from ymm2 into xmm0? No, alpha is in xmm0.
	# Let's use xmm4 or just use the low part
	# Actually, let's use a different approach:
	# We'll keep alpha and beta in xmm0/xmm1, so we need a temporary for the result.
	# Let's use xmm4 for the final dot product scalar.
	movsd	xmm4, ymm2	# xmm4 = lower 64 bits of ymm2 = sum of vector part
	
	# Apply: C[i*n + j] = beta * C[i*n + j] + alpha * d
	# r9 = C row, offset = 8*j
	leaq	(r9, r11, 8), r12
	vmulsd	xmm5, [r12], xmm1	# beta * C[i][j]
	vmulsd	xmm6, xmm4, xmm0	# alpha * d
	vaddsd	xmm5, xmm5, xmm6
	vmovsd	[r12], xmm5

	# advance j
	add	r11, 1
	# advance r10 by 8*m
	leaq	(r10, rsi, 8), r10
	jmp	.Linner_test

.Linner_end:
	# advance to next i
	add	rdx, 1		# i++
	# advance C row by 8*n
	leaq	(r9, rdi, 8), r9
	# advance A row i by 8*m
	leaq	(r8, rsi, 8), r8

.Louter_test:
	cmp	rdx, rdi		# i < n ?
	jb	.Louter_body

	vzeroupper
	pop	rbx
	ret

.Ldot_vec_body:
	vmovupd	ymm3, (r8, rax, 8)
	vmovupd	ymm7, (r10, rax, 8)
	vmulpd	ymm3, ymm3, ymm7
	vaddpd	ymm2, ymm2, ymm3
	add	rax, 4
	jmp	.Ldot_vec

.Ldot_tail_body:
	vmovsd	xmm5, (r8, rax, 8)
	vmovsd	xmm6, (r10, rax, 8)
	vmulsd	xmm5, xmm5, xmm6
	vaddsd	xmm4, xmm4, xmm5
	add	rax, 1
	jmp	.Ldot_tail

	.size	syrk, .-syrk
