# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
# D[i][j]  = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
#
# SysV args: ni=rdi nj=rsi nk=rdx nl=rcx alpha=xmm0 beta=xmm1
#            tmp=r8 A=r9, B/C/D on stack at 16/24/32(%rbp)

	.text
	.globl mm2
	.type mm2, @function
	.align 16
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# keep copies of scalars (xmm0/xmm1 get reused as scratch)
	vmovaps	%xmm0, %xmm3		# alpha
	vmovaps	%xmm1, %xmm7		# beta

	movq	16(%rbp), %r10		# B base

	# ==================================================================
	# PART 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
	# For each row i: zero tmp row, then for each k add
	# (alpha*A[i][k]) * B[k][j] vectorized over j (4 doubles/ymm).
	# ==================================================================
	movq	%rdi, %rax
	imulq	%rsi, %rax
	leaq	(%r8,%rax,8), %rbx	# end of tmp area
	movq	%r8, %r12		# tmp row base (current i)
	movq	%r9, %r13		# A row base (current i)

.Lp1_i:
	cmpq	%rbx, %r12
	jae	.Lp1_done

	# --- zero tmp row ---
	movq	%r12, %rax
	movq	%rsi, %r15		# remaining = nj
	vxorpd	%xmm0, %xmm0, %xmm0
.Lp1_zv:
	cmpq	$4, %r15
	jl	.Lp1_zt
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r15
	jmp	.Lp1_zv
.Lp1_zt:
	testq	%r15, %r15
	je	.Lp1_zd
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r15
	jmp	.Lp1_zt
.Lp1_zd:
	xorl	%r14d, %r14d		# k = 0
.Lp1_k:
	cmpq	%rdx, %r14
	jge	.Lp1_kd

	# bcast = alpha * A[i][k]
	vmovsd	(%r13,%r14,8), %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm0

	# rax = &B[k][0]
	movq	%r14, %rax
	imulq	%rsi, %rax
	leaq	(%r10,%rax,8), %rax

	movq	%rsi, %r15		# remaining j = nj
.Lp1_jv:
	cmpq	$4, %r15
	jl	.Lp1_jt
	vmovupd	(%r12), %ymm2		# tmp row vec
	vmovupd	(%rax), %ymm1		# B[k][j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, (%r12)
	addq	$32, %r12
	addq	$32, %rax
	subq	$4, %r15
	jmp	.Lp1_jv
.Lp1_jt:
	testq	%r15, %r15
	je	.Lp1_jd
	vmovsd	(%r12), %xmm2
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r12)
	addq	$8, %r12
	addq	$8, %rax
	decq	%r15
	jmp	.Lp1_jt
.Lp1_jd:
	# restore tmp row pointer to row start
	movq	%rsi, %rax
	shlq	$3, %rax
	subq	%rax, %r12
	incq	%r14
	jmp	.Lp1_k
.Lp1_kd:
	# advance to next rows of tmp and A
	movq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %r12		# tmp += nj*8
	movq	%rdx, %rax
	shlq	$3, %rax
	addq	%rax, %r13		# A += nk*8
	jmp	.Lp1_i
.Lp1_done:

	# ==================================================================
	# PART 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
	# For each row i: multiply D row by beta, then for each k add
	# tmp[i][k]*C[k][j] vectorized over j.
	# ==================================================================
	movq	%r8, %r13		# tmp row base (restart at row 0)
	movq	32(%rbp), %r12		# D row base (current i)
	movq	24(%rbp), %r10		# C base
	movq	%rcx, %r9
	shlq	$3, %r9			# nl*8 = C row stride in bytes
	vbroadcastsd %xmm7, %ymm5	# beta broadcast (keep in ymm5)

	xorl	%r14d, %r14d		# i = 0
.Lp2_i:
	cmpq	%rdi, %r14
	jge	.Lp2_done

	# --- D row *= beta ---
	movq	%r12, %rax
	movq	%rcx, %r15		# remaining = nl
.Lp2_sv:
	cmpq	$4, %r15
	jl	.Lp2_st
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm5, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	addq	$32, %rax
	subq	$4, %r15
	jmp	.Lp2_sv
.Lp2_st:
	testq	%r15, %r15
	je	.Lp2_sd
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)
	addq	$8, %rax
	decq	%r15
	jmp	.Lp2_st
.Lp2_sd:
	xorl	%edx, %edx		# k = 0  (k over nj)
.Lp2_k:
	cmpq	%rsi, %rdx
	jge	.Lp2_kd

	vbroadcastsd (%r13,%rdx,8), %ymm0	# tmp[i][k]

	# r11 = &C[k][0]
	movq	%rdx, %rax
	imulq	%r9, %rax
	leaq	(%r10,%rax), %r11

	movq	%r12, %rax		# D row pointer (advancing)
	movq	%rcx, %r15		# remaining j = nl
.Lp2_jv:
	cmpq	$4, %r15
	jl	.Lp2_jt
	vmovupd	(%r11), %ymm1		# C[k][j..j+3]
	vmovupd	(%rax), %ymm2		# D[j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	addq	$32, %rax
	addq	$32, %r11
	subq	$4, %r15
	jmp	.Lp2_jv
.Lp2_jt:
	testq	%r15, %r15
	je	.Lp2_jd
	vmovsd	(%r11), %xmm1
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)
	addq	$8, %rax
	addq	$8, %r11
	decq	%r15
	jmp	.Lp2_jt
.Lp2_jd:
	incq	%rdx
	jmp	.Lp2_k
.Lp2_kd:
	# advance to next rows: tmp += nj*8, D += nl*8
	movq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %r13
	addq	%r9, %r12
	incq	%r14
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	mov	%rbp, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size mm2, .-mm2
