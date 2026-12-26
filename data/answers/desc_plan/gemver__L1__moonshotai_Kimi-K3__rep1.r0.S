# gemver.S -- x86-64 (System V AMD64) implementation of gemver
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Argument locations at entry:
#   rdi  = n            xmm0 = alpha   xmm1 = beta
#   rsi  = A            rdx  = u1      rcx  = v1
#   r8   = u2           r9   = v2
#   [rsp+8]  = w        [rsp+16] = x
#   [rsp+24] = y        [rsp+32] = z
#
# Register plan (after pushing rbx,rbp,r12,r13,r14,r15):
#   rdi = n            rsi  = A base        r11 = row stride (8*n)
#   rbp = n4 = n & -4  r12  = x             r13 = y
#   r14 = z            r15  = w
#   ymm14 = alpha x4 (low lane xmm14 = scalar alpha)
#   ymm15 = beta  x4 (low lane xmm15 = scalar beta)
#   rbx = outer index, r10 = current row pointer, rax = inner index
#   r9  = n8 = n & -8 in pass 4
# After the 6 pushes the stack args are at 56(w), 64(x), 72(y), 80(z) off rsp.

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r15			# w
	movq	64(%rsp), %r12			# x
	movq	72(%rsp), %r13			# y
	movq	80(%rsp), %r14			# z

	leaq	(,%rdi,8), %r11			# row stride in bytes = 8*n
	movq	%rdi, %rbp
	andq	$-4, %rbp			# n4 = n rounded down to multiple of 4

	vbroadcastsd %xmm0, %ymm14		# alpha in all 4 lanes (also xmm14)
	vbroadcastsd %xmm1, %ymm15		# beta  in all 4 lanes (also xmm15)

# --------------------------------------------------------------------------
# Pass 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# --------------------------------------------------------------------------
	movq	%rsi, %r10			# r10 = &A[0][0]
	xorl	%ebx, %ebx			# i = 0
.Lp1_outer:
	vbroadcastsd (%rdx,%rbx,8), %ymm4	# u1[i] x4 (xmm4 = scalar copy)
	vbroadcastsd (%r8,%rbx,8), %ymm5	# u2[i] x4 (xmm5 = scalar copy)
	xorl	%eax, %eax			# j = 0
.Lp1_vec:
	cmpq	%rbp, %rax
	jge	.Lp1_tail_test
	vmovupd	(%rcx,%rax,8), %ymm0		# v1[j..j+3]
	vmovupd	(%r9,%rax,8), %ymm1		# v2[j..j+3]
	vmovupd	(%r10,%rax,8), %ymm2		# A[i][j..j+3]
	vmulpd	%ymm0, %ymm4, %ymm3		# u1[i]*v1[j..]
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm5, %ymm3		# u2[i]*v2[j..]
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_vec
.Lp1_tail_test:
	cmpq	%rdi, %rax
	jge	.Lp1_next
.Lp1_tail:
	vmovsd	(%rcx,%rax,8), %xmm6		# v1[j]
	vmovsd	(%r9,%rax,8), %xmm7		# v2[j]
	vmovsd	(%r10,%rax,8), %xmm8		# A[i][j]
	vmulsd	%xmm6, %xmm4, %xmm3		# u1[i]*v1[j]
	vaddsd	%xmm3, %xmm8, %xmm8
	vmulsd	%xmm7, %xmm5, %xmm3		# u2[i]*v2[j]
	vaddsd	%xmm3, %xmm8, %xmm8
	vmovsd	%xmm8, (%r10,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lp1_tail
.Lp1_next:
	addq	%r11, %r10			# next row of A
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jl	.Lp1_outer

# --------------------------------------------------------------------------
# Pass 2: x[i] += beta * A[j][i] * y[j]  (iterated row-wise over j)
# --------------------------------------------------------------------------
	movq	%rsi, %r10			# r10 = &A[0][0]
	xorl	%ebx, %ebx			# j = 0
.Lp2_outer:
	vbroadcastsd (%r13,%rbx,8), %ymm6	# y[j] x4 (xmm6 = scalar copy)
	xorl	%eax, %eax			# i = 0
.Lp2_vec:
	cmpq	%rbp, %rax
	jge	.Lp2_tail_test
	vmovupd	(%r12,%rax,8), %ymm0		# x[i..i+3]
	vmovupd	(%r10,%rax,8), %ymm1		# A[j][i..i+3]
	vmulpd	%ymm1, %ymm15, %ymm2		# beta * A
	vmulpd	%ymm6, %ymm2, %ymm2		# (beta*A) * y[j]
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_vec
.Lp2_tail_test:
	cmpq	%rdi, %rax
	jge	.Lp2_next
.Lp2_tail:
	vmovsd	(%r10,%rax,8), %xmm7		# A[j][i]
	vmovsd	(%r12,%rax,8), %xmm8		# x[i]
	vmulsd	%xmm7, %xmm15, %xmm9		# beta * A
	vmulsd	%xmm6, %xmm9, %xmm9		# (beta*A) * y[j]
	vaddsd	%xmm9, %xmm8, %xmm8
	vmovsd	%xmm8, (%r12,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lp2_tail
.Lp2_next:
	addq	%r11, %r10			# next row of A
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jl	.Lp2_outer

# --------------------------------------------------------------------------
# Pass 3: x[i] += z[i]
# --------------------------------------------------------------------------
	xorl	%eax, %eax
.Lp3_vec:
	cmpq	%rbp, %rax
	jge	.Lp3_tail_test
	vmovupd	(%r12,%rax,8), %ymm0
	vmovupd	(%r14,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lp3_vec
.Lp3_tail_test:
	cmpq	%rdi, %rax
	jge	.Lp4_setup
.Lp3_tail:
	vmovsd	(%r12,%rax,8), %xmm2
	vmovsd	(%r14,%rax,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r12,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lp3_tail

# --------------------------------------------------------------------------
# Pass 4: w[i] += alpha * sum_j A[i][j]*x[j]
# --------------------------------------------------------------------------
.Lp4_setup:
	movq	%rdi, %r9
	andq	$-8, %r9			# n8 = n rounded down to multiple of 8
	movq	%rsi, %r10			# r10 = &A[0][0]
	xorl	%ebx, %ebx			# i = 0
.Lp4_outer:
	vxorpd	%ymm8, %ymm8, %ymm8		# accumulator lanes 0..3
	vxorpd	%ymm9, %ymm9, %ymm9		# accumulator lanes 4..7
	xorl	%eax, %eax			# j = 0
.Lp4_main:
	cmpq	%r9, %rax
	jge	.Lp4_step4_test
	vmovupd	(%r10,%rax,8), %ymm2		# A[i][j..j+3]
	vmovupd	(%r12,%rax,8), %ymm3		# x[j..j+3]
	vmulpd	%ymm2, %ymm14, %ymm2		# alpha * A
	vmulpd	%ymm3, %ymm2, %ymm2		# (alpha*A) * x
	vaddpd	%ymm2, %ymm8, %ymm8
	vmovupd	32(%r10,%rax,8), %ymm4		# A[i][j+4..j+7]
	vmovupd	32(%r12,%rax,8), %ymm5		# x[j+4..j+7]
	vmulpd	%ymm4, %ymm14, %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm9, %ymm9
	addq	$8, %rax
	jmp	.Lp4_main
.Lp4_step4_test:
	cmpq	%rbp, %rax
	jge	.Lp4_reduce
	vmovupd	(%r10,%rax,8), %ymm2
	vmovupd	(%r12,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm14, %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm8, %ymm8
	addq	$4, %rax
.Lp4_reduce:
	vaddpd	%ymm9, %ymm8, %ymm8		# combine the two accumulators
	vextractf128 $1, %ymm8, %xmm9		# high 128 bits
	vaddpd	%xmm9, %xmm8, %xmm8		# fold into low 128 bits
	vunpckhpd %xmm8, %xmm8, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		# scalar row sum in xmm8 low lane
.Lp4_tail_test:
	cmpq	%rdi, %rax
	jge	.Lp4_w
.Lp4_tail:
	vmovsd	(%r10,%rax,8), %xmm2		# A[i][j]
	vmovsd	(%r12,%rax,8), %xmm3		# x[j]
	vmulsd	%xmm2, %xmm14, %xmm2		# alpha * A
	vmulsd	%xmm3, %xmm2, %xmm2		# (alpha*A) * x
	vaddsd	%xmm2, %xmm8, %xmm8
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lp4_tail
.Lp4_w:
	vmovsd	(%r15,%rbx,8), %xmm2		# w[i]
	vaddsd	%xmm8, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%rbx,8)
	addq	%r11, %r10			# next row of A
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jl	.Lp4_outer

# --------------------------------------------------------------------------
# Epilogue
# --------------------------------------------------------------------------
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
