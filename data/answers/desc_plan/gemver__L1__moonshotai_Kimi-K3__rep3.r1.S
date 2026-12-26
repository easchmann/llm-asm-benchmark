	.text
	.globl	gemver
	.type	gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 entry state:
#   rdi = n        rsi = A    rdx = u1   rcx = v1   r8 = u2   r9 = v2
#   xmm0 = alpha   xmm1 = beta
#   [rsp+8] = w    [rsp+16] = x   [rsp+24] = y   [rsp+32] = z
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Stack args are now shifted by 48 bytes.
	movq	%rdi, %rbx		# rbx = n  (must be saved BEFORE rdi is reused)
	movq	56(%rsp), %r10		# r10 = w
	movq	64(%rsp), %r15		# r15 = x
	movq	72(%rsp), %r11		# r11 = y
	movq	80(%rsp), %rdi		# rdi = z  (rdi free now that n is in rbx)

	vmovapd	%xmm0, %xmm14		# xmm14 = alpha
	vmovapd	%xmm1, %xmm15		# xmm15 = beta
	leaq	0(,%rbx,8), %rbp	# rbp = 8*n (row stride in bytes)
	movq	%rbx, %rax
	andq	$-4, %rax		# rax = n4 = n rounded down to multiple of 4

	# rsi = A base stays fixed; r13 walks rows; r12 = outer index; r14 = inner index.

# ===================== Pass 1: A += u1*v1^T + u2*v2^T =====================
	movq	%rsi, %r13		# r13 = &A[0][0]
	xorl	%r12d, %r12d		# i = 0
.Lp1_outer:
	cmpq	%rbx, %r12
	jge	.Lp1_done
	vbroadcastsd (%rdx,%r12,8), %ymm4	# ymm4 = u1[i]
	vbroadcastsd (%r8,%r12,8), %ymm5	# ymm5 = u2[i]
	xorl	%r14d, %r14d		# j = 0
.Lp1_vec:
	cmpq	%rax, %r14
	jge	.Lp1_scalar
	vmovupd	(%rcx,%r14,8), %ymm6	# v1[j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	(%r13,%r14,8), %ymm6, %ymm6	# += A[i][j..j+3]
	vmovupd	(%r9,%r14,8), %ymm7	# v2[j..j+3]
	vmulpd	%ymm5, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	vmovupd	%ymm6, (%r13,%r14,8)
	addq	$4, %r14
	jmp	.Lp1_vec
.Lp1_scalar:
	cmpq	%rbx, %r14
	jge	.Lp1_row_done
	vmovsd	(%rcx,%r14,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	(%r13,%r14,8), %xmm6, %xmm6
	vmovsd	(%r9,%r14,8), %xmm7
	vmulsd	%xmm5, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%r13,%r14,8)
	addq	$1, %r14
	jmp	.Lp1_scalar
.Lp1_row_done:
	addq	%rbp, %r13		# next row of A
	addq	$1, %r12
	jmp	.Lp1_outer
.Lp1_done:

# ========= Pass 2: x += beta * A^T y  (interchanged: row-wise over j) ========
	movq	%rsi, %r13		# r13 = &A[0][0]
	xorl	%r12d, %r12d		# j = 0
.Lp2_outer:
	cmpq	%rbx, %r12
	jge	.Lp2_done
	vmovsd	(%r11,%r12,8), %xmm5	# y[j]
	vmulsd	%xmm15, %xmm5, %xmm5	# beta * y[j]
	vbroadcastsd %xmm5, %ymm5	# ymm5 = beta*y[j] (AVX2)
	xorl	%r14d, %r14d		# i = 0
.Lp2_vec:
	cmpq	%rax, %r14
	jge	.Lp2_scalar
	vmovupd	(%r13,%r14,8), %ymm6	# A[j][i..i+3]
	vmulpd	%ymm5, %ymm6, %ymm6
	vaddpd	(%r15,%r14,8), %ymm6, %ymm6	# += x[i..i+3]
	vmovupd	%ymm6, (%r15,%r14,8)
	addq	$4, %r14
	jmp	.Lp2_vec
.Lp2_scalar:
	cmpq	%rbx, %r14
	jge	.Lp2_row_done
	vmovsd	(%r13,%r14,8), %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	(%r15,%r14,8), %xmm6, %xmm6
	vmovsd	%xmm6, (%r15,%r14,8)
	addq	$1, %r14
	jmp	.Lp2_scalar
.Lp2_row_done:
	addq	%rbp, %r13		# next row of A
	addq	$1, %r12
	jmp	.Lp2_outer
.Lp2_done:

# ===================== Pass 3: x += z =====================
	xorl	%r14d, %r14d
.Lp3_vec:
	cmpq	%rax, %r14
	jge	.Lp3_scalar
	vmovupd	(%r15,%r14,8), %ymm6
	vaddpd	(%rdi,%r14,8), %ymm6, %ymm6
	vmovupd	%ymm6, (%r15,%r14,8)
	addq	$4, %r14
	jmp	.Lp3_vec
.Lp3_scalar:
	cmpq	%rbx, %r14
	jge	.Lp3_done
	vmovsd	(%r15,%r14,8), %xmm6
	vaddsd	(%rdi,%r14,8), %xmm6, %xmm6
	vmovsd	%xmm6, (%r15,%r14,8)
	addq	$1, %r14
	jmp	.Lp3_scalar
.Lp3_done:

# ===================== Pass 4: w += alpha * (A x) =====================
	movq	%rsi, %r13		# r13 = &A[0][0]
	xorl	%r12d, %r12d		# i = 0
.Lp4_outer:
	cmpq	%rbx, %r12
	jge	.Lp4_done
	vxorpd	%ymm6, %ymm6, %ymm6	# 4-lane dot accumulator
	xorl	%r14d, %r14d		# j = 0
.Lp4_vec:
	cmpq	%rax, %r14
	jge	.Lp4_hsum
	vmovupd	(%r13,%r14,8), %ymm7	# A[i][j..j+3]
	vmulpd	(%r15,%r14,8), %ymm7, %ymm7	# * x[j..j+3]
	vaddpd	%ymm7, %ymm6, %ymm6
	addq	$4, %r14
	jmp	.Lp4_vec
.Lp4_hsum:
	vextractf128 $1, %ymm6, %xmm7
	vaddpd	%xmm7, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6	# xmm6 = dot so far
.Lp4_scalar:
	cmpq	%rbx, %r14
	jge	.Lp4_fin
	vmovsd	(%r13,%r14,8), %xmm7
	vmulsd	(%r15,%r14,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	addq	$1, %r14
	jmp	.Lp4_scalar
.Lp4_fin:
	vmulsd	%xmm14, %xmm6, %xmm6	# alpha * dot
	vaddsd	(%r10,%r12,8), %xmm6, %xmm6	# += w[i]
	vmovsd	%xmm6, (%r10,%r12,8)
	addq	%rbp, %r13		# next row of A
	addq	$1, %r12
	jmp	.Lp4_outer
.Lp4_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
