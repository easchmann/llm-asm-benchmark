	.file	"syrk.S"
	.text
	.globl	syrk
	.type	syrk, @function

/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * Row-major; C is n x n, A is n x m.
 * For j <= i:   C[i][j] = alpha * (A[i] . A[j]) + beta * C[i][j]
 * For j >  i:   C[i][j] is left untouched.
 *
 * System V AMD64: n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1,
 *                 C = %rdx, A = %rcx
 *
 * Note on the plan: "rotating" four accumulators across loop iterations of a
 * non-unrolled loop is not possible, so the k-loop is unrolled by 16 doubles
 * (4 ymm groups) with 4 independent accumulators; residual ymm groups use a
 * single accumulator and are merged into the same sum.  Everything else in the
 * plan is followed.
 */

	.p2align	4
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# rbx = n
	movq	%rsi, %r12		# r12 = m
	movq	%rdx, %r13		# r13 = C
	movq	%rcx, %r14		# r14 = A

	xorl	%esi, %esi		# i = 0
	movq	%r14, %r15		# r15 = pAi = A + 8*m*i
	movq	%r13, %rbp		# rbp = pCi = C + 8*n*i

	.p2align	4
.Li_loop:				# i = 0 .. n-1  (n >= 1: do-while)
	xorl	%edi, %edi		# j = 0
	movq	%r14, %rax		# rax = pAj = A + 8*m*j
	movq	%rbp, %rdx		# rdx = &C[i][0]

	.p2align	4
.Lj_loop:				# j = 0 .. i  (do-while)
	movq	%r15, %rcx		# cursor over row i of A
	movq	%rax, %r8		# cursor over row j of A

	movq	%r12, %r9
	shrq	$2, %r9			# r9  = m >> 2 : number of ymm groups
	movq	%r9, %r11
	shrq	$2, %r11		# r11 = number of 4-group blocks
	andq	$3, %r9			# r9  = leftover ymm groups
	movq	%r12, %r10
	andq	$3, %r10		# r10 = scalar tail (m & 3)

	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%xmm15, %xmm15, %xmm15

	# ---- k vector loop, 16 doubles per iteration, 4 independent sums ----
	testq	%r11, %r11
	jz	.Lk_quad_done
	.p2align	4
.Lk_quad:
	vmovupd	 (%rcx),   %ymm6
	vmovupd	 32(%rcx), %ymm7
	vmovupd	 64(%rcx), %ymm8
	vmovupd	 96(%rcx), %ymm9
	vmovupd	 (%r8),    %ymm10
	vmovupd	 32(%r8),  %ymm11
	vmovupd	 64(%r8),  %ymm12
	vmovupd	 96(%r8),  %ymm13
	vmulpd	%ymm10, %ymm6, %ymm6
	vmulpd	%ymm11, %ymm7, %ymm7
	vmulpd	%ymm12, %ymm8, %ymm8
	vmulpd	%ymm13, %ymm9, %ymm9
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm9, %ymm5, %ymm5
	addq	$128, %rcx
	addq	$128, %r8
	decq	%r11
	jnz	.Lk_quad
.Lk_quad_done:

	# ---- leftover ymm groups (0 .. 3), 4 doubles per iteration ----
	testq	%r9, %r9
	jz	.Lk_grp_done
.Lk_grp:
	vmovupd	(%rcx), %ymm6
	vmovupd	(%r8),  %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	addq	$32, %rcx
	addq	$32, %r8
	decq	%r9
	jnz	.Lk_grp
.Lk_grp_done:

	# ---- scalar tail: the last m & 3 elements ----
	testq	%r10, %r10
	jz	.Lk_tail_done
.Lk_tail:
	vmovsd	(%rcx), %xmm6
	vmovsd	(%r8),  %xmm7
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm15, %xmm15
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r10
	jnz	.Lk_tail
.Lk_tail_done:

	# ---- horizontal reduction and the update of C[i][j] ----
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm15, %xmm2, %xmm2	# dot = A[i] . A[j]

	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dot
	vmovsd	(%rdx), %xmm4		# C[i][j]
	vmulsd	%xmm1, %xmm4, %xmm4	# beta * C[i][j]
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)		# C[i][j] = result

	incq	%rdi
	leaq	(%rax, %r12, 8), %rax	# pAj += 8*m
	addq	$8, %rdx		# &C[i][j+1]
	cmpq	%rsi, %rdi
	jbe	.Lj_loop		# continue while j <= i

	incq	%rsi
	leaq	(%r15, %r12, 8), %r15	# pAi += 8*m
	leaq	(%rbp, %rbx, 8), %rbp	# pCi += 8*n
	cmpq	%rbx, %rsi
	jb	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
