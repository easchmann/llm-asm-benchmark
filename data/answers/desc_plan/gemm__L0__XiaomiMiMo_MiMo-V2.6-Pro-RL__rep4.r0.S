	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	# System V AMD64 arguments:
	#   rdi = ni, rsi = nj, rdx = nk
	#   xmm0 = alpha, xmm1 = beta
	#   rcx = C, r8 = A, r9 = B
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ---- setup -------------------------------------------------
	movq	%rsi, %r12
	shlq	$3, %r12		# r12 = nj*8  (row stride of B and C)
	movq	%rsi, %r13
	shrq	$2, %r13		# r13 = nvec = nj>>2
	movq	%r9, %rbp		# rbp = B base (r9 still holds B here)
	movq	%rsi, %r9
	andq	$3, %r9			# r9  = tail = nj&3
	movq	%r8, %r15		# r15 = running pointer into A
	movq	%rcx, %r14		# r14 = start of current C row

	vbroadcastsd	%xmm1, %ymm15	# beta repeated in 4 lanes
	vmovddup	%xmm1, %xmm14	# beta repeated in 2 lanes

.Li_loop:				# rdi = number of rows left (>= 1)
	movq	%rbp, %r11		# r11 = B row cursor, restarts at B each i
	movq	%rdx, %r8		# r8  = k counter = nk
	movq	%r14, %rcx		# rcx = walking pointer into current C row

	# ---- phase A: C[i][*] *= beta -----------------------------
	movq	%r13, %rax
	testq	%rax, %rax
	jz	.Lscale_tail
.Lscale_vec:
	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx)
	addq	$32, %rcx
	decq	%rax
	jnz	.Lscale_vec

.Lscale_tail:
	testb	$2, %r9b
	jz	.Lscale_1
	vmovupd	(%rcx), %xmm5
	vmulpd	%xmm14, %xmm5, %xmm5
	vmovupd	%xmm5, (%rcx)
	addq	$16, %rcx
.Lscale_1:
	testb	$1, %r9b
	jz	.Lk_loop
	vmovsd	(%rcx), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx)

	# ---- phase B: k loop, C[i][*] += (alpha*A[i][k]) * B[k][*] --
.Lk_loop:
	vmovsd	(%r15), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	# xmm2 = s = alpha * A[i][k]
	addq	$8, %r15		# A element stride = 8 bytes

	vbroadcastsd	%xmm2, %ymm3	# s in 4 lanes
	vmovddup	%xmm2, %xmm6	# s in 2 lanes

	movq	%r14, %rcx		# C cursor restarts at row start
	movq	%r11, %r10		# B cursor starts at B[k][0]

	movq	%r13, %rax
	testq	%rax, %rax
	jz	.Lacc_tail
.Lacc_vec:
	vmovupd	(%r10), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	(%rcx), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx)
	addq	$32, %rcx
	addq	$32, %r10
	decq	%rax
	jnz	.Lacc_vec

.Lacc_tail:
	testb	$2, %r9b
	jz	.Lacc_1
	vmovupd	(%r10), %xmm5
	vmulpd	%xmm6, %xmm5, %xmm5
	vaddpd	(%rcx), %xmm5, %xmm5
	vmovupd	%xmm5, (%rcx)
	addq	$16, %rcx
	addq	$16, %r10
.Lacc_1:
	testb	$1, %r9b
	jz	.Lk_next
	vmovsd	(%r10), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	(%rcx), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx)

.Lk_next:
	addq	%r12, %r11		# next row of B
	decq	%r8			# one more k
	jnz	.Lk_loop

	# ---- next row ---------------------------------------------
	addq	%r12, %r14		# next row of C
				# (r15 already points at A[i+1][0])
	decq	%rdi
	jnz	.Li_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
