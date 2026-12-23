# gesummv.S  -- AVX2 x86-64 (System V AMD64 ABI, GNU as, AT&T syntax)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# Register usage on entry:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A   (n x n, row major)
#   rdx = B   (n x n, row major)
#   rcx = tmp (n)
#   r8  = x   (n)
#   r9  = y   (n)
#
# For every row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*sum_j B[i][j]*x[j]
#
# The dot products are done with 4-wide AVX/AVX2 chunks (two independent
# accumulation chains per dot product), a 4-wide clean-up and a scalar
# remainder.  Only caller-saved registers are used and no stack is needed.

	.text
	.p2align 4
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %r10		# r10 = rows still to be processed

	.p2align 4
.Lrow:
	# ---- accumulators for row i -----------------------------
	vpxor	%ymm8,  %ymm8,  %ymm8	# sum A even chunk
	vpxor	%ymm9,  %ymm9,  %ymm9	# sum A odd  chunk
	vpxor	%ymm10, %ymm10, %ymm10	# sum B even chunk
	vpxor	%ymm11, %ymm11, %ymm11	# sum B odd  chunk
	vpxor	%xmm12, %xmm12, %xmm12	# scalar tail  (A)
	vpxor	%xmm13, %xmm13, %xmm13	# scalar tail  (B)
	xorl	%r11d, %r11d		# j = 0

	# ---- main loop: 8 elements per iteration ----------------
	leaq	-7(%rdi), %rax		# rax = n - 7
	cmpq	%rax, %r11
	jge	.Lvec4

	.p2align 4
.Lloop8:
	vmovupd	(%rsi,%r11,8),   %ymm2	# A[i][j .. j+3]
	vmovupd	32(%rsi,%r11,8), %ymm3	# A[i][j+4 .. j+7]
	vmovupd	(%rdx,%r11,8),   %ymm4	# B[i][j .. j+3]
	vmovupd	32(%rdx,%r11,8), %ymm5	# B[i][j+4 .. j+7]
	vmovupd	(%r8,%r11,8),    %ymm6	# x[j .. j+3]
	vmovupd	32(%r8,%r11,8),  %ymm7	# x[j+4 .. j+7]

	vmulpd	%ymm6, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm8, %ymm8
	vaddpd	%ymm3, %ymm9, %ymm9

	vmulpd	%ymm6, %ymm4, %ymm4
	vmulpd	%ymm7, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm10, %ymm10
	vaddpd	%ymm5, %ymm11, %ymm11

	addq	$8, %r11
	cmpq	%rax, %r11
	jl	.Lloop8

	# ---- clean-up loop: 4 elements per iteration ------------
	.p2align 4
.Lvec4:
	leaq	-3(%rdi), %rax		# rax = n - 3
	cmpq	%rax, %r11
	jge	.Lscalar

	.p2align 4
.Lloop4:
	vmovupd	(%rsi,%r11,8), %ymm2
	vmovupd	(%rdx,%r11,8), %ymm3
	vmovupd	(%r8,%r11,8),  %ymm4
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm8,  %ymm8
	vaddpd	%ymm3, %ymm10, %ymm10
	addq	$4, %r11
	cmpq	%rax, %r11
	jl	.Lloop4

	# ---- scalar remainder ----------------------------------
	.p2align 4
.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lreduce

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi,%r11,8), %xmm2
	vmovsd	(%rdx,%r11,8), %xmm3
	vmovsd	(%r8,%r11,8),  %xmm4
	vmulsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm12, %xmm12
	vaddsd	%xmm3, %xmm13, %xmm13
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Lscalar_loop

	# ---- horizontal symmetric reduction --------------------
	.p2align 4
.Lreduce:
	vaddpd	%ymm9,  %ymm8,  %ymm8		# merge even/odd chains
	vaddpd	%ymm11, %ymm10, %ymm10
	vextractf128 $1, %ymm8,  %xmm2
	vextractf128 $1, %ymm10, %xmm3
	vaddpd	%xmm2, %xmm8,  %xmm8
	vaddpd	%xmm3, %xmm10, %xmm10
	vhaddpd	%xmm8,  %xmm8,  %xmm8
	vhaddpd	%xmm10, %xmm10, %xmm10
	vaddsd	%xmm12, %xmm8,  %xmm8		# xmm8  = tmp[i]
	vaddsd	%xmm13, %xmm10, %xmm11		# xmm11 = sum_j B[i][j]*x[j]

	# ---- y[i] = alpha*tmp[i] + beta*sum_B -----------------
	vmulsd	%xmm8,  %xmm0, %xmm2		# alpha * tmp[i]
	vmulsd	%xmm11, %xmm1, %xmm3		# beta  * sum_B
	vaddsd	%xmm3,  %xmm2, %xmm2		# y[i]

	vmovsd	%xmm8, (%rcx)			# tmp[i]
	vmovsd	%xmm2, (%r9)			# y[i]

	# ---- next row -----------------------------------------
	leaq	(%rsi,%rdi,8), %rsi		# A += n
	leaq	(%rdx,%rdi,8), %rdx		# B += n
	addq	$8, %rcx			# tmp++
	addq	$8, %r9				# y++
	decq	%r10
	jnz	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
