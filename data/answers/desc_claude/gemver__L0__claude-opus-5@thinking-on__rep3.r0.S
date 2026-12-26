	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A,
# rdx = u1, rcx = v1, r8 = u2, r9 = v2,
# 8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z   (at entry)

gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		# w
	movq	64(%rsp), %r11		# x
	movq	72(%rsp), %r12		# y
	movq	80(%rsp), %r13		# z

	vbroadcastsd %xmm0, %ymm14	# alpha broadcast
	vbroadcastsd %xmm1, %ymm15	# beta  broadcast

	movq	%rdi, %r14
	shlq	$3, %r14		# row stride in bytes = n*8
	movq	%rdi, %r15
	andq	$-4, %r15		# n rounded down to multiple of 4

	testq	%rdi, %rdi
	jle	.Lend

#------------------------------------------------------------------
# Loop 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#------------------------------------------------------------------
	xorq	%rax, %rax		# i = 0
	movq	%rsi, %rbx		# row pointer = A
.L1i:
	vbroadcastsd (%rdx,%rax,8), %ymm2	# u1[i]
	vbroadcastsd (%r8,%rax,8), %ymm3	# u2[i]
	xorq	%rbp, %rbp		# j = 0
.L1j:
	cmpq	%r15, %rbp
	jge	.L1t
	vmovupd	(%rbx,%rbp,8), %ymm4
	vmulpd	(%rcx,%rbp,8), %ymm2, %ymm5	# u1[i]*v1[j]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	(%r9,%rbp,8), %ymm3, %ymm6	# u2[i]*v2[j]
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbx,%rbp,8)
	addq	$4, %rbp
	jmp	.L1j
.L1t:
	cmpq	%rdi, %rbp
	jge	.L1d
	vmovsd	(%rbx,%rbp,8), %xmm4
	vmulsd	(%rcx,%rbp,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%rbp,8), %xmm3, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx,%rbp,8)
	incq	%rbp
	jmp	.L1t
.L1d:
	addq	%r14, %rbx
	incq	%rax
	cmpq	%rdi, %rax
	jl	.L1i

#------------------------------------------------------------------
# Loop 2:  x[i] += beta * A[j][i] * y[j]
# loops interchanged (j outer) -> row-major access, identical
# accumulation order per element of x
#------------------------------------------------------------------
	xorq	%rax, %rax		# j = 0
	movq	%rsi, %rbx		# row pointer = A + j*n
.L2j:
	vbroadcastsd (%r12,%rax,8), %ymm3	# y[j]
	xorq	%rbp, %rbp		# i = 0
.L2i:
	cmpq	%r15, %rbp
	jge	.L2t
	vmulpd	(%rbx,%rbp,8), %ymm15, %ymm4	# beta*A[j][i]
	vmulpd	%ymm3, %ymm4, %ymm4		# * y[j]
	vaddpd	(%r11,%rbp,8), %ymm4, %ymm4	# + x[i]
	vmovupd	%ymm4, (%r11,%rbp,8)
	addq	$4, %rbp
	jmp	.L2i
.L2t:
	cmpq	%rdi, %rbp
	jge	.L2d
	vmulsd	(%rbx,%rbp,8), %xmm15, %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	(%r11,%rbp,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rbp,8)
	incq	%rbp
	jmp	.L2t
.L2d:
	addq	%r14, %rbx
	incq	%rax
	cmpq	%rdi, %rax
	jl	.L2j

#------------------------------------------------------------------
# Loop 3:  x[i] += z[i]
#------------------------------------------------------------------
	xorq	%rbp, %rbp
.L3v:
	cmpq	%r15, %rbp
	jge	.L3t
	vmovupd	(%r11,%rbp,8), %ymm4
	vaddpd	(%r13,%rbp,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rbp,8)
	addq	$4, %rbp
	jmp	.L3v
.L3t:
	cmpq	%rdi, %rbp
	jge	.L3d
	vmovsd	(%r11,%rbp,8), %xmm4
	vaddsd	(%r13,%rbp,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rbp,8)
	incq	%rbp
	jmp	.L3t
.L3d:

#------------------------------------------------------------------
# Loop 4:  w[i] += sum_j alpha * A[i][j] * x[j]
#------------------------------------------------------------------
	movq	%rdi, %r9
	andq	$-8, %r9		# n rounded down to multiple of 8
	xorq	%rax, %rax		# i = 0
	movq	%rsi, %rbx		# row pointer = A + i*n
.L4i:
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm6, %ymm6, %ymm6
	xorq	%rbp, %rbp		# j = 0
.L4j8:
	cmpq	%r9, %rbp
	jge	.L4j4
	vmulpd	(%rbx,%rbp,8), %ymm14, %ymm5
	vmulpd	(%r11,%rbp,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	32(%rbx,%rbp,8), %ymm14, %ymm7
	vmulpd	32(%r11,%rbp,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	addq	$8, %rbp
	jmp	.L4j8
.L4j4:
	vaddpd	%ymm6, %ymm4, %ymm4
	cmpq	%r15, %rbp
	jge	.L4h
	vmulpd	(%rbx,%rbp,8), %ymm14, %ymm5
	vmulpd	(%r11,%rbp,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$4, %rbp
.L4h:
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
.L4t:
	cmpq	%rdi, %rbp
	jge	.L4d
	vmulsd	(%rbx,%rbp,8), %xmm14, %xmm5
	vmulsd	(%r11,%rbp,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	incq	%rbp
	jmp	.L4t
.L4d:
	vaddsd	(%r10,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r10,%rax,8)
	addq	%r14, %rbx
	incq	%rax
	cmpq	%rdi, %rax
	jl	.L4i

.Lend:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
