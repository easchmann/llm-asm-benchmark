	.text
	.globl	gemver
	.type	gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64 argument locations at entry:
#   %rdi = n      %xmm0 = alpha  %xmm1 = beta
#   %rsi = A      %rdx = u1      %rcx = v1
#   %r8  = u2     %r9  = v2
#   8(%rsp) = w   16(%rsp) = x   24(%rsp) = y   32(%rsp) = z
#
# After the six pushes below: w=56(%rsp), x=64(%rsp), y=72(%rsp), z=80(%rsp).
#
# Persistent register map:
#   %rdi = n            %rbx = A base       %rbp = 8*n (row stride, bytes)
#   %rsi = n4 = n & -4  %r12 = x            %r13 = w
#   %r14 = y            %r15 = z            %xmm0 = alpha   %xmm1 = beta
#   %r10 = i            %r11 = j            %rax = current row pointer
gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rbx		# rbx = A
	movq	56(%rsp), %r13		# r13 = w
	movq	64(%rsp), %r12		# r12 = x
	movq	72(%rsp), %r14		# r14 = y
	movq	80(%rsp), %r15		# r15 = z
	movq	%rdi, %rbp
	shlq	$3, %rbp		# rbp = 8*n
	movq	%rdi, %rsi
	andq	$-4, %rsi		# rsi = n4 = n & -4

# ----------------------------------------------------------------------
# Stage 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ----------------------------------------------------------------------
	xorl	%r10d, %r10d		# i = 0
	movq	%rbx, %rax		# row pointer = A
.Ls1_i:
	cmpq	%rdi, %r10
	jge	.Ls1_done
	vmovsd	(%rdx,%r10,8), %xmm2	# u1[i]
	vbroadcastsd %xmm2, %ymm2	# ymm2 = {u1[i],...}; low lane = scalar copy
	vmovsd	(%r8,%r10,8), %xmm3	# u2[i]
	vbroadcastsd %xmm3, %ymm3	# ymm3 = {u2[i],...}; low lane = scalar copy
	xorl	%r11d, %r11d		# j = 0
.Ls1_jv:
	cmpq	%rsi, %r11
	jge	.Ls1_jt
	vmovupd (%rcx,%r11,8), %ymm4	# v1[j..j+3]
	vmulpd	%ymm4, %ymm2, %ymm4	# u1[i]*v1[j..]
	vmovupd (%rax,%r11,8), %ymm6	# A[i][j..]
	vaddpd	%ymm4, %ymm6, %ymm6	# A + u1*v1
	vmovupd (%r9,%r11,8), %ymm5	# v2[j..j+3]
	vmulpd	%ymm5, %ymm3, %ymm5	# u2[i]*v2[j..]
	vaddpd	%ymm5, %ymm6, %ymm6	# (A + u1*v1) + u2*v2
	vmovupd %ymm6, (%rax,%r11,8)
	addq	$4, %r11
	jmp	.Ls1_jv
.Ls1_jt:
	cmpq	%rdi, %r11
	jge	.Ls1_next
	vmovsd	(%rax,%r11,8), %xmm6	# A[i][j]
	vmovsd	(%rcx,%r11,8), %xmm4	# v1[j]
	vmulsd	%xmm4, %xmm2, %xmm4	# u1[i]*v1[j]
	vaddsd	%xmm4, %xmm6, %xmm6
	vmovsd	(%r9,%r11,8), %xmm5	# v2[j]
	vmulsd	%xmm5, %xmm3, %xmm5	# u2[i]*v2[j]
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%rax,%r11,8)
	addq	$1, %r11
	jmp	.Ls1_jt
.Ls1_next:
	addq	%rbp, %rax		# next row of A
	addq	$1, %r10
	jmp	.Ls1_i
.Ls1_done:

# ----------------------------------------------------------------------
# Stage 2, phase A: x[j] += (beta*y[i]) * A[i][j]   (sum over i, row-major)
# ----------------------------------------------------------------------
	xorl	%r10d, %r10d		# i = 0
	movq	%rbx, %rax		# row pointer = A
.Ls2_i:
	cmpq	%rdi, %r10
	jge	.Ls2A_done
	vmovsd	(%r14,%r10,8), %xmm2	# y[i]
	vmulsd	%xmm1, %xmm2, %xmm3	# t = beta*y[i]
	vbroadcastsd %xmm3, %ymm3	# ymm3 = {t,...}; low lane = scalar copy
	xorl	%r11d, %r11d		# j = 0
.Ls2_jv:
	cmpq	%rsi, %r11
	jge	.Ls2_jt
	vmovupd (%rax,%r11,8), %ymm4	# A[i][j..]
	vmulpd	%ymm3, %ymm4, %ymm4	# t*A[i][j..]
	vmovupd (%r12,%r11,8), %ymm5	# x[j..]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%r12,%r11,8)
	addq	$4, %r11
	jmp	.Ls2_jv
.Ls2_jt:
	cmpq	%rdi, %r11
	jge	.Ls2_next
	vmovsd	(%rax,%r11,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4	# t*A[i][j]
	vmovsd	(%r12,%r11,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%r11,8)
	addq	$1, %r11
	jmp	.Ls2_jt
.Ls2_next:
	addq	%rbp, %rax
	addq	$1, %r10
	jmp	.Ls2_i
.Ls2A_done:

# ----------------------------------------------------------------------
# Stage 2, phase B: x[j] += z[j]
# ----------------------------------------------------------------------
	xorl	%r11d, %r11d		# j = 0
.Ls2B_jv:
	cmpq	%rsi, %r11
	jge	.Ls2B_jt
	vmovupd (%r15,%r11,8), %ymm4	# z[j..]
	vmovupd (%r12,%r11,8), %ymm5	# x[j..]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%r12,%r11,8)
	addq	$4, %r11
	jmp	.Ls2B_jv
.Ls2B_jt:
	cmpq	%rdi, %r11
	jge	.Ls2B_done
	vmovsd	(%r15,%r11,8), %xmm4
	vmovsd	(%r12,%r11,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%r11,8)
	addq	$1, %r11
	jmp	.Ls2B_jt
.Ls2B_done:

# ----------------------------------------------------------------------
# Stage 3: w[i] += alpha * (sum over j of A[i][j]*x[j])
# ----------------------------------------------------------------------
	xorl	%r10d, %r10d		# i = 0
	movq	%rbx, %rax		# row pointer = A
.Ls3_i:
	cmpq	%rdi, %r10
	jge	.Ls3_done
	vxorpd	%ymm7, %ymm7, %ymm7	# 4 partial sums
	xorl	%r11d, %r11d		# j = 0
.Ls3_jv:
	cmpq	%rsi, %r11
	jge	.Ls3_red
	vmovupd (%rax,%r11,8), %ymm4	# A[i][j..]
	vmulpd	(%r12,%r11,8), %ymm4, %ymm4	# A[i][j..]*x[j..]
	vaddpd	%ymm4, %ymm7, %ymm7
	addq	$4, %r11
	jmp	.Ls3_jv
.Ls3_red:
	vextractf128 $1, %ymm7, %xmm6
	vaddpd	%xmm6, %xmm7, %xmm7	# lane0+lane2, lane1+lane3
	vunpckhpd %xmm7, %xmm7, %xmm6
	vaddsd	%xmm6, %xmm7, %xmm7	# total in low 64 bits of xmm7
.Ls3_jt:
	cmpq	%rdi, %r11
	jge	.Ls3_fin
	vmovsd	(%rax,%r11,8), %xmm4	# A[i][j]
	vmulsd	(%r12,%r11,8), %xmm4, %xmm4	# A[i][j]*x[j]
	vaddsd	%xmm4, %xmm7, %xmm7
	addq	$1, %r11
	jmp	.Ls3_jt
.Ls3_fin:
	vmulsd	%xmm0, %xmm7, %xmm7	# alpha * sum
	vaddsd	(%r13,%r10,8), %xmm7, %xmm7	# w[i] + alpha*sum
	vmovsd	%xmm7, (%r13,%r10,8)
	addq	%rbp, %rax
	addq	$1, %r10
	jmp	.Ls3_i
.Ls3_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
