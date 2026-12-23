	.file	"gemm.s"
	.globl	gemm
	.type	gemm, @function
	.text
	.p2align 4
gemm:
	push	rbp
	mov	rbp, rsp
	push	r15
	push	r14
	push	r13
	push	r12
	push	r11
	push	rbx
	sub	rsp, 32

	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk
	# xmm0 = alpha, xmm1 = beta
	# rcx = C, r8 = A, r9 = B

	# Save nk in r11
	mov	r11, rdx		# r11 = nk

	# Save pointers and dimensions
	mov	r12, rdi		# r12 = ni
	mov	r13, rsi		# r13 = nj
	mov	rbx, r8		# rbx = A
	mov	r14, r9		# r14 = B
	mov	r15, rcx		# r15 = C

	# Save alpha and beta
	vmovsd	xmm2, xmm0		# xmm2 = alpha
	vmovsd	xmm3, xmm1		# xmm3 = beta

	# Loop over i
	mov	rax, 0
.Li_loop:
	cmp	rax, r12
	jge	.Ldone

	# C_row = C + i * nj
	mov	r8, rax
	imul	r8, r13
	add	r8, r15		# r8 = &C[i][0]

	# Apply beta to C[i][0..nj-1]
	# Use scalar loops to handle any nj
	mov	rcx, r8		# ptr to C[i][0]
	mov	rdx, r13		# count = nj
	jmp	.Lbeta_check
.Lbeta_loop:
	vmovsd	xmm4, [rcx]
	vmulsd	xmm4, xmm3
	vmovsd	[rcx], xmm4
	add	rcx, 8
	dec	rdx
.Lbeta_check:
	test	rdx, rdx
	jg	.Lbeta_loop

	# Loop over k
	mov	r10, 0
.Lk_loop:
	cmp	r10, r11
	jge	.Lk_done

	# a = A[i][k] = A + i*nk + k
	mov	rcx, rax
	imul	rcx, r11
	add	rcx, r10
	add	rcx, rbx		# rcx = &A[i][k]
	vmovsd	xmm4, [rcx]	# xmm4 = A[i][k]

	# B_row = B + k*nj
	mov	r9, r10
	imul	r9, r13
	add	r9, r14		# r9 = &B[k][0]

	# C_row pointer (recompute since we may have clobbered)
	mov	rcx, rax
	imul	rcx, r13
	add	rcx, r15		# rcx = &C[i][0]

	# Inner loop over j
	mov	rdx, 0		# j = 0
.Lj_loop:
	cmp	rdx, r13
	jge	.Lj_done

	# Load B[k][j]
	vmovsd	xmm5, [r9+rdx*8]	# B[k][j]

	# Compute alpha * A[i][k] * B[k][j]
	vmulsd	xmm5, xmm4		# xmm5 = A[i][k] * B[k][j]
	vmulsd	xmm5, xmm2		# xmm5 = alpha * A[i][k] * B[k][j]

	# Load C[i][j], add, store
	vmovsd	xmm6, [rcx+rdx*8]	# C[i][j]
	vaddsd	xmm6, xmm5		# C[i][j] + alpha*A[i][k]*B[k][j]
	vmovsd	[rcx+rdx*8], xmm6	# store back

	inc	rdx
	jmp	.Lj_loop
.Lj_done:

	inc	r10
	jmp	.Lk_loop
.Lk_done:

	inc	rax
	jmp	.Li_loop

.Ldone:
	add	rsp, 32
	pop	rbx
	pop	r11
	pop	r12
	pop	r13
	pop	r14
	pop	r15
	pop	rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
