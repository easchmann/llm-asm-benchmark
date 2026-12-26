# gesummv(n, alpha, beta, A, B, tmp, x, y)
#
# System V AMD64 ABI argument map:
#   rdi  = long n
#   xmm0 = double alpha     (preserved until the final multiply)
#   xmm1 = double beta
#   rsi  = const double *A          (row pointer, advanced each row)
#   rdx  = const double *B          (row pointer, advanced each row)
#   rcx  = double *tmp              (write pointer, advanced each row)
#   r8   = const double *x          (fixed)
#   r9   = double *y                (write pointer, advanced each row)
#
# Register usage inside the loop:
#   r10  = remaining columns in the current row
#   r11  = remaining rows
#   rax  = byte offset j*8 inside the current row
#   ymm8/ymm9  = partial sums of A row * x  (8 lanes)
#   ymm10/ymm11 = partial sums of B row * x (8 lanes)
#   xmm2/xmm3 = scalar tail sums for A and B rows
#
# Only caller-saved registers are modified.

	.text
	.globl	gesummv
	.type	gesummv,@function
	.p2align	4
gesummv:
	cmpq	$1, %rdi			# n >= 1 always, but be safe
	jl	.Ldone

	movq	%rdi, %r11			# rows left

.Lrow:
	xorl	%eax, %eax			# byte offset j*8 inside the row
	movq	%rdi, %r10			# columns left in the row

	vxorpd	%ymm8, %ymm8, %ymm8		# A-row partial sums
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10		# B-row partial sums
	vxorpd	%ymm11, %ymm11, %ymm11

	cmpq	$8, %r10
	jb	.Lcols_tail

	.p2align 4
.Lcols_vec:
	vmovupd	(%r8,%rax), %ymm2		# x[j .. j+3]
	vmovupd	32(%r8,%rax), %ymm3		# x[j+4 .. j+7]

	vmovupd	(%rsi,%rax), %ymm4		# A[i][j .. j+3]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm8, %ymm8
	vmovupd	32(%rsi,%rax), %ymm5		# A[i][j+4 .. j+7]
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm9, %ymm9

	vmovupd	(%rdx,%rax), %ymm6		# B[i][j .. j+3]
	vmulpd	%ymm2, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm10, %ymm10
	vmovupd	32(%rdx,%rax), %ymm7		# B[i][j+4 .. j+7]
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm11, %ymm11

	addq	$64, %rax
	subq	$8, %r10
	cmpq	$8, %r10
	jae	.Lcols_vec

.Lcols_tail:
	vxorpd	%xmm2, %xmm2, %xmm2		# scalar tail sum for the A row
	vxorpd	%xmm3, %xmm3, %xmm3		# scalar tail sum for the B row
	testq	%r10, %r10
	jz	.Lreduce

.Lcols_tail_loop:
	vmovsd	(%r8,%rax), %xmm4		# x[j]
	vmovsd	(%rsi,%rax), %xmm5		# A[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	(%rdx,%rax), %xmm5		# B[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	addq	$8, %rax
	decq	%r10
	jnz	.Lcols_tail_loop

.Lreduce:
	vaddpd	%ymm9, %ymm8, %ymm8		# fold the 8 partials to 4
	vaddpd	%ymm11, %ymm10, %ymm10

	vextractf128	$1, %ymm8, %xmm12	# pairwise fold to 2
	vextractf128	$1, %ymm10, %xmm13
	vaddpd	%xmm8, %xmm12, %xmm12
	vaddpd	%xmm10, %xmm13, %xmm13

	vpermilpd	$1, %xmm12, %xmm14	# pairwise fold to 1
	vpermilpd	$1, %xmm13, %xmm15
	vaddsd	%xmm14, %xmm12, %xmm12		# tmp[i] sum (8 terms)
	vaddsd	%xmm15, %xmm13, %xmm13		# y[i]   sum (8 terms)

	vaddsd	%xmm2, %xmm12, %xmm12		# plus the scalar tail terms
	vaddsd	%xmm3, %xmm13, %xmm13

	vmovsd	%xmm12, (%rcx)			# tmp[i]
	vmulsd	%xmm0, %xmm12, %xmm12		# alpha * tmp[i]
	vmulsd	%xmm1, %xmm13, %xmm13		# beta  * y[i]
	vaddsd	%xmm13, %xmm12, %xmm12
	vmovsd	%xmm12, (%r9)			# y[i]

	addq	$8, %rcx
	addq	$8, %r9
	leaq	(%rsi,%rdi,8), %rsi		# next row of A
	leaq	(%rdx,%rdi,8), %rdx		# next row of B
	decq	%r11
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
