	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	# args: n in rdi, m in rsi, C in rdx, A in rcx; alpha in xmm0, beta in xmm1
	push	rbx

	# rbx = m & -4
	movq	rbx, rsi
	andq	rbx, $-4

	# r11 = C (current row pointer)
	movq	r11, rdx
	# r10 = A (current row i pointer)
	movq	r10, rcx
	# r9 = A (current row j pointer)
	movq	r9, rcx

	# outer loop: i from 0 to n-1
	movq	rdx, $0		# i = 0
	jmp	.Louter_test

.Louter_body:
	# For this row i, r11 points to C[i*n], r10 points to A[i*m]
	# inner loop: j from 0 to i
	movq	r12, $0		# j = 0
	movq	r9, rcx		# r9 = A (start of row j)
.Linner_test:
	cmpq	r12, rdx		# j <= i ? (rdx = i)
	ja	.Linner_end

	# compute dot product d = sum_k A[i*m+k] * A[j*m+k]
	# r10 = row i of A, r9 = row j of A
	vxorps	ymm2, ymm2, ymm2
	movq	rax, $0		# k = 0
	vxorps	ymm3, ymm3, ymm3	# ymm3 will accumulate scalar tail

.Ldot_vec:
	cmpq	rax, rbx		# k < m & ~3 ?
	jb	.Ldot_vec_body
.Ldot_vec_end:
	# scalar tail
.Ldot_tail:
	cmpq	rax, rsi		# k < m ?
	jb	.Ldot_tail_body
.Ldot_tail_end:
	# reduce ymm2: sum the 4 lanes
	vmovaps	ymm4, ymm2
	vpsrldq	ymm4, ymm4, $8
	vaddpd	ymm2, ymm2, ymm4
	vpsrldq	ymm4, ymm4, $8
	vaddpd	ymm2, ymm2, ymm4
	# now ymm2[0] has the sum of the vector part
	# add scalar tail part (ymm3)
	vaddpd	ymm2, ymm2, ymm3
	# extract scalar from ymm2 into xmm4
	vmovsd	xmm4, ymm2

	# Apply: C[i*n + j] = beta * C[i*n + j] + alpha * d
	# r11 = C row, offset = 8*j
	leaq	(r11, r12, 8), r8
	vmulsd	xmm5, (r8), xmm1	# beta * C[i][j]
	vmulsd	xmm6, xmm4, xmm0	# alpha * d
	vaddsd	xmm5, xmm5, xmm6
	vmovsd	(r8), xmm5

	# advance j
	addq	r12, $1
	# advance r9 by 8*m
	leaq	(r9, rsi, 8), r9
	jmp	.Linner_test

.Linner_end:
	# advance to next i
	addq	rdx, $1		# i++
	# advance C row by 8*n
	leaq	(r11, rdi, 8), r11
	# advance A row i by 8*m
	leaq	(r10, rsi, 8), r10

.Louter_test:
	cmpq	rdx, rdi		# i < n ?
	jb	.Louter_body

	vzeroupper
	pop	rbx
	ret

.Ldot_vec_body:
	vmovupd	ymm4, (r10, rax, 8)
	vmovupd	ymm5, (r9, rax, 8)
	vmulpd	ymm4, ymm4, ymm5
	vaddpd	ymm2, ymm2, ymm4
	addq	rax, $4
	jmp	.Ldot_vec

.Ldot_tail_body:
	vmovsd	xmm4, (r10, rax, 8)
	vmovsd	xmm5, (r9, rax, 8)
	vmulsd	xmm4, xmm4, xmm5
	vaddsd	xmm3, xmm3, xmm4
	addq	rax, $1
	jmp	.Ldot_tail

	.size	syrk, .-syrk
