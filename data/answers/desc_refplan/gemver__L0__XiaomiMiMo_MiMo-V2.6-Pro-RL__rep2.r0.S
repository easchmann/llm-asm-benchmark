	.file	"gemver.S"
	.text

/*
 * void gemver(long n, double alpha, double beta,
 *             double *A, const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * System V AMD64:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
 *   xmm0 = alpha, xmm1 = beta, and w/x/y/z on the stack at
 *   8/16/24/32(%rsp) on entry.
 *
 * A is row-major n x n; all loops are done with unaligned AVX moves.
 */

	.p2align 5
	.globl	gemver
	.type	gemver, @function
gemver:
	# ---------------- prologue -------------------------------------
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# after 5 pushes the stack arguments are 40 bytes lower
	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %rbx		# y
	movq	72(%rsp), %r12		# z

	# broadcast alpha / beta to all four lanes (ymm0 / ymm1 stay live)
	vpermilpd	$0, %xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0
	vpermilpd	$0, %xmm1, %xmm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1

	movq	%rdi, %r15
	andq	$-4, %r15		# r15 = n & ~3  (vector limit)

	# ================================================================
	# 1) A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
	# ================================================================
	movq	%rsi, %r13		# r13 = &A[i][0] (advances by 8n)
	xorl	%r14d, %r14d		# i = 0
.Lrow1:
	vbroadcastsd	(%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd	(%r8,%r14,8), %ymm3	# u2[i]

	xorl	%eax, %eax		# j = 0
	cmpq	%r15, %rax
	jge	.Ltail1
.Lvec1:
	vmovupd	(%r13,%rax,8), %ymm4		# A[i][j..]
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm5	# u1[i]*v1[j]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	(%r9,%rax,8), %ymm3, %ymm5	# u2[i]*v2[j]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lvec1
.Ltail1:
	cmpq	%rdi, %rax
	jge	.Lnext1
.Lscal1:
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%rax,8), %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lscal1
.Lnext1:
	leaq	(%r13,%rdi,8), %r13		# next row of A
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lrow1

	# ================================================================
	# 2) x[i] = x[i] + beta * A[j][i] * y[j]
	#    traversed row by row:  x[c] += t*r's A element
	# ================================================================
	movq	%rsi, %r13		# r13 = &A[r][0]
	xorl	%r14d, %r14d		# r = 0
.Lrow2:
	vbroadcastsd	(%rbx,%r14,8), %ymm2	# y[r]
	vmulpd	%ymm1, %ymm2, %ymm2		# t = beta * y[r]

	xorl	%eax, %eax		# c = 0
	cmpq	%r15, %rax
	jge	.Ltail2
.Lvec2:
	vmovupd	(%r11,%rax,8), %ymm3		# x[c..]
	vmulpd	(%r13,%rax,8), %ymm2, %ymm4	# t * A[r][c]
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lvec2
.Ltail2:
	cmpq	%rdi, %rax
	jge	.Lnext2
.Lscal2:
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%r13,%rax,8), %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lscal2
.Lnext2:
	leaq	(%r13,%rdi,8), %r13		# next row of A
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lrow2

	# ================================================================
	# 3) x[i] = x[i] + z[i]
	# ================================================================
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jge	.Ltail3
.Lvec3:
	vmovupd	(%r11,%rax,8), %ymm2
	vaddpd	(%r12,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lvec3
.Ltail3:
	cmpq	%rdi, %rax
	jge	.Lend3
.Lscal3:
	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lscal3
.Lend3:

	# ================================================================
	# 4) w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
	#    dot product with four independent accumulators
	# ================================================================
	movq	%rdi, %r8
	andq	$-16, %r8		# r8 = n & ~15  (16-element unroll limit)
	movq	%rsi, %r13		# r13 = &A[i][0]
	xorl	%r14d, %r14d		# i = 0
.Lrow4:
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5

	cmpq	%r8, %rax
	jge	.Lvec4
.Lvec16:
	vmovupd	(%r13,%rax,8), %ymm6
	vmovupd	(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	32(%r13,%rax,8), %ymm6
	vmovupd	32(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	vmovupd	64(%r13,%rax,8), %ymm6
	vmovupd	64(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	vmovupd	96(%r13,%rax,8), %ymm6
	vmovupd	96(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5

	addq	$16, %rax
	cmpq	%r8, %rax
	jl	.Lvec16

.Lvec4:
	cmpq	%r15, %rax
	jge	.Lscal4prep
.Lvec4l:
	vmovupd	(%r13,%rax,8), %ymm6
	vmovupd	(%r11,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lvec4l

.Lscal4prep:
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar tail accumulators
	cmpq	%rdi, %rax
	jge	.Lred4
.Lscal4:
	vmovsd	(%r13,%rax,8), %xmm7
	vmulsd	(%r11,%rax,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lscal4

.Lred4:
	# horizontal reduction of the four accumulator vectors
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	# [s0+s2 , s1+s3]
	vunpckhpd	%xmm2, %xmm2, %xmm3	# (s1+s3) in lane 0
	vaddsd	%xmm3, %xmm2, %xmm3	# d = (s0+s2)+(s1+s3)
	vaddsd	%xmm6, %xmm3, %xmm3	# plus scalar tail

	# w[i] = w[i] + alpha * d
	vmulsd	%xmm0, %xmm3, %xmm3	# alpha * d   (xmm0 lane 0 = alpha)
	vmovsd	(%r10,%r14,8), %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)

	leaq	(%r13,%rdi,8), %r13		# next row of A
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lrow4

	# ---------------- epilogue -------------------------------------
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
