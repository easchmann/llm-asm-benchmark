	.text
	.globl	mvt
	.type	mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Fused single pass over A (row r per outer iteration):
#   x1[r]    += sum_c A[r*n+c] * y_1[c]        (dot product, 4-wide + tail)
#   x2[c]    += A[r*n+c] * y_2[r]  for all c   (rank-1 update)
mvt:
	pushq	%rbx
	leaq	(,%rdi,8), %rax			# rax = 8*n        (row byte length)
	movq	%rdi, %rbx
	andq	$-4, %rbx
	leaq	(,%rbx,8), %rbx			# rbx = 8*(n & ~3) (vector byte bound)
	xorl	%r10d, %r10d			# r10 = r = 0

.Lrow_loop:
	vxorpd	%ymm0, %ymm0, %ymm0		# ymm0 = vector dot accumulator
	vxorpd	%xmm5, %xmm5, %xmm5		# xmm5 = scalar tail accumulator
	vbroadcastsd (%r8,%r10,8), %ymm1	# ymm1 = y_2[r] in all 4 lanes
	xorl	%r11d, %r11d			# r11 = byte column offset c

	# ---- vector phase: full 4-double chunks of the row ----
	testq	%rbx, %rbx
	je	.Ltail_check
.Lvec_loop:
	vmovupd	(%r9,%r11), %ymm2		# A[r][c..c+3]
	vmulpd	(%rcx,%r11), %ymm2, %ymm3	# A * y_1
	vaddpd	%ymm3, %ymm0, %ymm0		# dot accumulator
	vmulpd	%ymm1, %ymm2, %ymm4		# A * y_2[r]
	vaddpd	(%rdx,%r11), %ymm4, %ymm4	# + x2
	vmovupd	%ymm4, (%rdx,%r11)		# x2[c..c+3] += y_2[r]*A[r][c..c+3]
	addq	$32, %r11
	cmpq	%rbx, %r11
	jl	.Lvec_loop

	# ---- scalar tail phase: last n % 4 columns ----
.Ltail_check:
	cmpq	%rax, %r11
	jge	.Lreduce
.Ltail_loop:
	vmovsd	(%r9,%r11), %xmm2		# A[r][c]
	vmulsd	(%rcx,%r11), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5		# tail dot accumulator
	vmulsd	%xmm1, %xmm2, %xmm4		# A[r][c] * y_2[r]
	vaddsd	(%rdx,%r11), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11)		# x2[c] += y_2[r]*A[r][c]
	addq	$8, %r11
	cmpq	%rax, %r11
	jl	.Ltail_loop

	# ---- reduce dot product and commit x1[r] ----
.Lreduce:
	vextractf128 $1, %ymm0, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0		# fold upper 128 into lower
	vunpckhpd %xmm0, %xmm0, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0		# fold the two doubles
	vaddsd	%xmm5, %xmm0, %xmm0		# + scalar tail contributions
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	# + original x1[r]
	vmovsd	%xmm0, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9		# advance A by one row (8*n bytes)
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow_loop

	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
