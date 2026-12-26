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
	push	rbx
	sub	rsp, 16

	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk
	# xmm0 = alpha, xmm1 = beta
	# rcx = C, r8 = A, r9 = B

	mov	r12, rdi		# r12 = ni
	mov	r13, rsi		# r13 = nj
	mov	r14, rdx		# r14 = nk
	vmovsd	xmm2, xmm0		# xmm2 = alpha
	vmovsd	xmm3, xmm1		# xmm3 = beta
	mov	r15, rcx		# r15 = C
	mov	rbx, r8		# rbx = A
	mov	r14, r9		# r14 = B (overwriting nk, let me use r11 for nk)

	# Let me redo: save nk elsewhere
	# Actually I overwrote r14. Let me use:
	# r12 = ni
	# r13 = nj
	# r14 = B
	# I need nk. Let me use rdi for nk temporarily? No.

	# New register plan:
	# r12 = ni
	# r13 = nj
	# rbx = A
	# r14 = B
	# r15 = C
	# r11 = nk (use r11)
	# xmm2 = alpha
	# xmm3 = beta

	mov	r11, rdx		# r11 = nk (I need to do this before overwriting r14)

	# Redo:
	mov	r12, rdi		# ni
	mov	r13, rsi		# nj
	mov	r11, rdx		# nk
	vmovsd	xmm2, xmm0		# alpha
	vmovsd	xmm3, xmm1		# beta
	mov	r15, rcx		# C
	mov	rbx, r8		# A
	mov	r14, r9		# B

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
	mov	rcx, r8		# ptr
	mov	r9, r13		# count = nj
.Lbeta_loop:
	test	r9, r9
	jle	.Lbeta_done
	cmp	r9, 2
	jl	.Lbeta_one
	vmovupd xmm4, [rcx]
	vmulpd  xmm4, xmm3
	vmovupd [rcx], xmm4
	add	rcx, 16
	sub	r9, 2
	jmp	.Lbeta_loop
.Lbeta_one:
	vmovsd  xmm4, [rcx]
	vmulsd  xmm4, xmm3
	vmovsd  [rcx], xmm4
.Lbeta_done:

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

	# For each j: C[i][j] += alpha * A[i][k] * B[k][j]
	# C[i][j] is at C + i*nj + j
	# B[k][j] is at B + k*nj + j

	# C_row = &C[i][0] (already computed as r8, but let me recompute to be safe)
	# Actually r8 might have been modified. Let me recompute.
	mov	rcx, rax
	imul	rcx, r13
	add	rcx, r15		# rcx = &C[i][0]

	# B_row = B + k*nj
	mov	r9, r10
	imul	r9, r13
	add	r9, r14		# r9 = &B[k][0]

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
	add	rsp, 16
	pop	rbx
	pop	r12
	pop	r13
	pop	r14
	pop	r15
	pop	rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
