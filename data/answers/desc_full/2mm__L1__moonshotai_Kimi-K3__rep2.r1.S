	.text
	.globl	mm2
	.type	mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV ABI:
#   %rdi = ni   %rsi = nj   %rdx = nk   %rcx = nl
#   %xmm0 = alpha   %xmm1 = beta
#   %r8 = tmp   %r9 = A
#   stack at entry: B = 8(%rsp), C = 16(%rsp), D = 24(%rsp)

mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# after 6 pushes: B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)

	# -----------------------------------------------------------
	# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	# -----------------------------------------------------------
	movq	56(%rsp), %r15		# r15 = B
	vxorps	%ymm13, %ymm13, %ymm13	# all zero

	xorq	%rbx, %rbx		# i = 0
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done

	# r13 = tmp + i*nj (row pointer)
	movq	%rbx, %rax
	imulq	%rsi, %rax
	leaq	(%r8,%rax,8), %r13
	# r14 = A + i*nk (row pointer)
	movq	%rbx, %rax
	imulq	%rdx, %rax
	leaq	(%r9,%rax,8), %r14

	# zero tmp row i
	xorq	%r12, %r12		# j = 0
	movq	%rsi, %rax
	andq	$-4, %rax		# nj rounded down to multiple of 4
.Lp1_zv:
	cmpq	%rax, %r12
	jge	.Lp1_zr
	vmovups	%ymm13, (%r13,%r12,8)
	addq	$4, %r12
	jmp	.Lp1_zv
.Lp1_zr:
	cmpq	%rsi, %r12
	jge	.Lp1_k_init
	vmovsd	%xmm13, (%r13,%r12,8)
	incq	%r12
	jmp	.Lp1_zr

.Lp1_k_init:
	xorq	%rbp, %rbp		# k = 0
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_k_done

	# ymm12 = broadcast(alpha * A[i][k])
	vmovsd	(%r14,%rbp,8), %xmm12
	vmulsd	%xmm0, %xmm12, %xmm12
	vbroadcastsd %xmm12, %ymm12

	# r10 = B + k*nj (row pointer)
	movq	%rbp, %rax
	imulq	%rsi, %rax
	leaq	(%r15,%rax,8), %r10

	# tmp[i][j] += t * B[k][j] for all j
	xorq	%r12, %r12		# j = 0
	movq	%rsi, %rax
	andq	$-4, %rax
.Lp1_jv:
	cmpq	%rax, %r12
	jge	.Lp1_jr
	vmovups	(%r10,%r12,8), %ymm11
	vmulpd	%ymm12, %ymm11, %ymm11
	vmovups	(%r13,%r12,8), %ymm10
	vaddpd	%ymm10, %ymm11, %ymm11
	vmovups	%ymm11, (%r13,%r12,8)
	addq	$4, %r12
	jmp	.Lp1_jv
.Lp1_jr:
	cmpq	%rsi, %r12
	jge	.Lp1_j_done
	vmovsd	(%r10,%r12,8), %xmm11
	vmulsd	%xmm12, %xmm11, %xmm11
	vmovsd	(%r13,%r12,8), %xmm10
	vaddsd	%xmm10, %xmm11, %xmm11
	vmovsd	%xmm11, (%r13,%r12,8)
	incq	%r12
	jmp	.Lp1_jr
.Lp1_j_done:
	incq	%rbp
	jmp	.Lp1_k
.Lp1_k_done:
	incq	%rbx
	jmp	.Lp1_i
.Lp1_done:

	# -----------------------------------------------------------
	# Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
	# -----------------------------------------------------------
	movq	64(%rsp), %r15		# r15 = C
	movq	72(%rsp), %r14		# r14 = D
	vbroadcastsd %xmm1, %ymm14	# ymm14 = beta in all 4 lanes

	xorq	%rbx, %rbx		# i = 0
.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Lp2_done

	# r13 = tmp + i*nj (row pointer)
	movq	%rbx, %rax
	imulq	%rsi, %rax
	leaq	(%r8,%rax,8), %r13
	# r11 = D + i*nl (row pointer)
	movq	%rbx, %rax
	imulq	%rcx, %rax
	leaq	(%r14,%rax,8), %r11

	# scale D row i by beta
	xorq	%r12, %r12		# j = 0
	movq	%rcx, %rax
	andq	$-4, %rax		# nl rounded down to multiple of 4
.Lp2_sv:
	cmpq	%rax, %r12
	jge	.Lp2_sr
	vmovups	(%r11,%r12,8), %ymm10
	vmulpd	%ymm14, %ymm10, %ymm10
	vmovups	%ymm10, (%r11,%r12,8)
	addq	$4, %r12
	jmp	.Lp2_sv
.Lp2_sr:
	cmpq	%rcx, %r12
	jge	.Lp2_s_done
	vmovsd	(%r11,%r12,8), %xmm10
	vmulsd	%xmm1, %xmm10, %xmm10
	vmovsd	%xmm10, (%r11,%r12,8)
	incq	%r12
	jmp	.Lp2_sr
.Lp2_s_done:

	xorq	%rbp, %rbp		# k = 0
.Lp2_k:
	cmpq	%rsi, %rbp
	jge	.Lp2_k_done

	# ymm12 = broadcast(tmp[i][k])
	vmovsd	(%r13,%rbp,8), %xmm12
	vbroadcastsd %xmm12, %ymm12

	# r10 = C + k*nl (row pointer)
	movq	%rbp, %rax
	imulq	%rcx, %rax
	leaq	(%r15,%rax,8), %r10

	# D[i][j] += t * C[k][j] for all j
	xorq	%r12, %r12		# j = 0
	movq	%rcx, %rax
	andq	$-4, %rax
.Lp2_jv:
	cmpq	%rax, %r12
	jge	.Lp2_jr
	vmovups	(%r10,%r12,8), %ymm11
	vmulpd	%ymm12, %ymm11, %ymm11
	vmovups	(%r11,%r12,8), %ymm10
	vaddpd	%ymm10, %ymm11, %ymm11
	vmovups	%ymm11, (%r11,%r12,8)
	addq	$4, %r12
	jmp	.Lp2_jv
.Lp2_jr:
	cmpq	%rcx, %r12
	jge	.Lp2_j_done
	vmovsd	(%r10,%r12,8), %xmm11
	vmulsd	%xmm12, %xmm11, %xmm11
	vmovsd	(%r11,%r12,8), %xmm10
	vaddsd	%xmm10, %xmm11, %xmm11
	vmovsd	%xmm11, (%r11,%r12,8)
	incq	%r12
	jmp	.Lp2_jr
.Lp2_j_done:
	incq	%rbp
	jmp	.Lp2_k
.Lp2_k_done:
	incq	%rbx
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
