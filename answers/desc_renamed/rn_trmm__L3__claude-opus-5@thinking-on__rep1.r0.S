	.text
	.globl tri_left_apply
	.type tri_left_apply, @function

# void tri_left_apply(double *X, long cols, const double *L, double factor, long dim)
#   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
# X <- factor * L^T * X   (L unit lower triangular, column-major)
tri_left_apply:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vmovapd	%xmm0, %xmm15		# factor
	testq	%rcx, %rcx
	jle	.Lexit
	testq	%rsi, %rsi
	jle	.Lexit

	leaq	0(,%rcx,8), %r10	# r10 = dim*8  (column stride in bytes)
	movq	%rdi, %r9		# r9  = pointer to current X column
	movq	%rsi, %r8		# r8  = columns remaining

	cmpq	$2, %r8
	jl	.Lsingle_col

# ======================= two X columns at a time =======================
.Lpair_col:
	xorq	%r11, %r11		# i = 0
	movq	%rdx, %r12		# r12 = L + i*dim*8
	leaq	(%r9,%r10), %rbp	# rbp = second X column

.Lpair_row:
	movq	%rcx, %r13
	subq	%r11, %r13
	decq	%r13			# n = dim-1-i  (dot length)
	leaq	8(%r12,%r11,8), %r14	# &L[i*dim + i + 1]
	leaq	8(%r9,%r11,8), %r15	# &X0[i+1]
	leaq	8(%rbp,%r11,8), %rbx	# &X1[i+1]

	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	movq	%r13, %rax		# remaining elements
	cmpq	$8, %rax
	jl	.Lp4

.Lp8:
	vmovupd	(%r14), %ymm3
	vmovupd	32(%r14), %ymm4
	vmovupd	(%r15), %ymm5
	vmovupd	32(%r15), %ymm6
	vmulpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	(%rbx), %ymm7
	vmovupd	32(%rbx), %ymm10
	vmulpd	%ymm3, %ymm7, %ymm7
	vmulpd	%ymm4, %ymm10, %ymm10
	vaddpd	%ymm7, %ymm8, %ymm8
	vaddpd	%ymm10, %ymm9, %ymm9
	addq	$64, %r14
	addq	$64, %r15
	addq	$64, %rbx
	subq	$8, %rax
	cmpq	$8, %rax
	jge	.Lp8

.Lp4:
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm9, %ymm8, %ymm8
	cmpq	$4, %rax
	jl	.Lp1
	vmovupd	(%r14), %ymm3
	vmovupd	(%r15), %ymm5
	vmovupd	(%rbx), %ymm7
	vmulpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm7, %ymm8, %ymm8
	addq	$32, %r14
	addq	$32, %r15
	addq	$32, %rbx
	subq	$4, %rax

.Lp1:
	vextractf128 $1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm0		# acc for column 0
	vextractf128 $1, %ymm8, %xmm4
	vaddpd	%xmm4, %xmm8, %xmm8
	vunpckhpd %xmm8, %xmm8, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm11		# acc for column 1
	testq	%rax, %rax
	jz	.Lpstore

.Lpsc:
	vmovsd	(%r14), %xmm3
	vmovsd	(%r15), %xmm5
	vmovsd	(%rbx), %xmm7
	vmulsd	%xmm3, %xmm5, %xmm5
	vmulsd	%xmm3, %xmm7, %xmm7
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	%xmm7, %xmm11, %xmm11
	addq	$8, %r14
	addq	$8, %r15
	addq	$8, %rbx
	decq	%rax
	jnz	.Lpsc

.Lpstore:
	vaddsd	(%r9,%r11,8), %xmm0, %xmm0	# + X(i,j)  (diagonal is 1)
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r11,8)
	vaddsd	(%rbp,%r11,8), %xmm11, %xmm11
	vmulsd	%xmm15, %xmm11, %xmm11
	vmovsd	%xmm11, (%rbp,%r11,8)

	addq	%r10, %r12			# next column of L
	incq	%r11
	cmpq	%rcx, %r11
	jl	.Lpair_row

	leaq	(%r9,%r10,2), %r9		# advance two X columns
	subq	$2, %r8
	cmpq	$2, %r8
	jge	.Lpair_col

# ======================= one X column at a time =======================
.Lsingle_col:
	testq	%r8, %r8
	jz	.Lexit
	xorq	%r11, %r11			# i = 0
	movq	%rdx, %r12			# L + i*dim*8

.Ls_row:
	movq	%rcx, %r13
	subq	%r11, %r13
	decq	%r13				# n = dim-1-i
	leaq	8(%r12,%r11,8), %r14
	leaq	8(%r9,%r11,8), %r15

	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	movq	%r13, %rax
	cmpq	$8, %rax
	jl	.Ls4

.Ls8:
	vmovupd	(%r14), %ymm3
	vmovupd	32(%r14), %ymm4
	vmovupd	(%r15), %ymm5
	vmovupd	32(%r15), %ymm6
	vmulpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	$64, %r14
	addq	$64, %r15
	subq	$8, %rax
	cmpq	$8, %rax
	jge	.Ls8

.Ls4:
	vaddpd	%ymm2, %ymm1, %ymm1
	cmpq	$4, %rax
	jl	.Ls1
	vmovupd	(%r14), %ymm3
	vmovupd	(%r15), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$32, %r14
	addq	$32, %r15
	subq	$4, %rax

.Ls1:
	vextractf128 $1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm0
	testq	%rax, %rax
	jz	.Lsstore

.Lssc:
	vmovsd	(%r14), %xmm3
	vmulsd	(%r15), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	addq	$8, %r14
	addq	$8, %r15
	decq	%rax
	jnz	.Lssc

.Lsstore:
	vaddsd	(%r9,%r11,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r11,8)

	addq	%r10, %r12
	incq	%r11
	cmpq	%rcx, %r11
	jl	.Ls_row

	addq	%r10, %r9
	decq	%r8
	jnz	.Lsingle_col

.Lexit:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	tri_left_apply, .-tri_left_apply
	.section	.note.GNU-stack,"",@progbits
