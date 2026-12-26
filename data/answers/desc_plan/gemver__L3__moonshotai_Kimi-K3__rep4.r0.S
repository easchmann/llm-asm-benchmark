	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Incoming (SysV ABI):
#   rdi = n    rsi = A   rdx = u1  rcx = v1  r8 = u2  r9 = v2
#   xmm0 = alpha  xmm1 = beta
#   8(%rsp)=w  16(%rsp)=x  24(%rsp)=y  32(%rsp)=z   (at entry)
#
# After the 6 pushes below:
#   56(%rsp)=w  64(%rsp)=x  72(%rsp)=y  80(%rsp)=z
#
# Persistent map (whole function):
#   rbx = n          r10 = 8*n (A row stride, bytes)
#   r11 = n & -4     r12 = A
#   r13 = u1         r14 = v1
#   r15 = u2         rbp = v2
#   rdi = w          rsi = x
#   rdx = y          rcx = z
#   xmm0 = alpha     xmm1 = beta
# Loop registers: r9 = i, r8 = &A[i][0], rax = j.

gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# n
	movq	%rsi, %r12		# A
	movq	%rdx, %r13		# u1
	movq	%rcx, %r14		# v1
	movq	%r8,  %r15		# u2
	movq	%r9,  %rbp		# v2
	movq	56(%rsp), %rdi		# w
	movq	64(%rsp), %rsi		# x
	movq	72(%rsp), %rdx		# y
	movq	80(%rsp), %rcx		# z

	leaq	(,%rbx,8), %r10		# row stride of A in bytes
	movq	%rbx, %r11
	andq	$-4, %r11		# n rounded down to multiple of 4

#======================================================================
# Pass 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#======================================================================
	xorq	%r9, %r9		# i = 0
	movq	%r12, %r8		# row pointer = A
.Lp1_outer:
	cmpq	%rbx, %r9
	jge	.Lp1_done
	vbroadcastsd (%r13,%r9,8), %ymm2	# u1[i] splat
	vbroadcastsd (%r15,%r9,8), %ymm3	# u2[i] splat
	xorq	%rax, %rax		# j = 0
.Lp1_vec:
	cmpq	%r11, %rax
	jge	.Lp1_tail
	vmovupd	(%r8,%rax,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%r14,%rax,8), %ymm5	# v1[j..j+3]
	vmulpd	%ymm5, %ymm2, %ymm5	# u1[i]*v1[j]
	vaddpd	%ymm5, %ymm4, %ymm4	# A + u1*v1
	vmovupd	(%rbp,%rax,8), %ymm6	# v2[j..j+3]
	vmulpd	%ymm6, %ymm3, %ymm6	# u2[i]*v2[j]
	vaddpd	%ymm6, %ymm4, %ymm4	# (A + u1*v1) + u2*v2
	vmovupd	%ymm4, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_vec
.Lp1_tail:
	cmpq	%rbx, %rax
	jge	.Lp1_row_done
	vmovsd	(%r8,%rax,8), %xmm4
	vmovsd	(%r14,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%rbp,%rax,8), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rax,8)
	incq	%rax
	jmp	.Lp1_tail
.Lp1_row_done:
	addq	%r10, %r8		# next row of A
	incq	%r9
	jmp	.Lp1_outer
.Lp1_done:

#======================================================================
# Pass 2: x[j] += beta*A[i][j]*y[i]  (i outer, j inner, row-major),
#         then x[j] += z[j]
#======================================================================
	vbroadcastsd %xmm1, %ymm8	# beta splat
	xorq	%r9, %r9
	movq	%r12, %r8
.Lp2_outer:
	cmpq	%rbx, %r9
	jge	.Lp2_done
	vbroadcastsd (%rdx,%r9,8), %ymm2	# y[i] splat
	xorq	%rax, %rax
.Lp2_vec:
	cmpq	%r11, %rax
	jge	.Lp2_tail
	vmovupd	(%r8,%rax,8), %ymm3	# A[i][j..j+3]
	vmulpd	%ymm3, %ymm8, %ymm4	# beta*A[i][j]
	vmulpd	%ymm2, %ymm4, %ymm4	# (beta*A[i][j])*y[i]
	vmovupd	(%rsi,%rax,8), %ymm5	# x[j..j+3]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%rbx, %rax
	jge	.Lp2_row_done
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm8, %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%rsi,%rax,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rsi,%rax,8)
	incq	%rax
	jmp	.Lp2_tail
.Lp2_row_done:
	addq	%r10, %r8
	incq	%r9
	jmp	.Lp2_outer
.Lp2_done:

	# x[j] += z[j]
	xorq	%rax, %rax
.Lpz_vec:
	cmpq	%r11, %rax
	jge	.Lpz_tail
	vmovupd	(%rsi,%rax,8), %ymm4
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.Lpz_vec
.Lpz_tail:
	cmpq	%rbx, %rax
	jge	.Lpz_done
	vmovsd	(%rsi,%rax,8), %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%rax,8)
	incq	%rax
	jmp	.Lpz_tail
.Lpz_done:

#======================================================================
# Pass 3: w[i] += alpha * (dot product of A row i with x)
#======================================================================
	vbroadcastsd %xmm0, %ymm9	# alpha splat
	xorq	%r9, %r9
	movq	%r12, %r8
.Lp3_outer:
	cmpq	%rbx, %r9
	jge	.Lp3_done
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator = 0
	xorq	%rax, %rax
.Lp3_vec:
	cmpq	%r11, %rax
	jge	.Lp3_hsum
	vmovupd	(%r8,%rax,8), %ymm4	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm9, %ymm4	# alpha*A[i][j]
	vmovupd	(%rsi,%rax,8), %ymm5	# x[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm4	# (alpha*A[i][j])*x[j]
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	$4, %rax
	jmp	.Lp3_vec
.Lp3_hsum:
	vextractf128 $1, %ymm3, %xmm4	# fold 4 lanes into 1
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd %xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
.Lp3_tail:
	cmpq	%rbx, %rax
	jge	.Lp3_store
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm9, %xmm4	# alpha*A[i][j]
	vmovsd	(%rsi,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4	# * x[j]
	vaddsd	%xmm4, %xmm3, %xmm3
	incq	%rax
	jmp	.Lp3_tail
.Lp3_store:
	vmovsd	(%rdi,%r9,8), %xmm4	# w[i]
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdi,%r9,8)
	addq	%r10, %r8
	incq	%r9
	jmp	.Lp3_outer
.Lp3_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
