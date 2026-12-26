/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C = alpha * A * A^T + beta * C   on the lower triangle of C (j <= i).
 *
 * System V AMD64:  %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta,
 *                  %rdx = C,  %rcx = A.
 */

	.file	"syrk.S"

	.text
	.globl	syrk
	.type	syrk, @function
	.p2align 4
syrk:
	pushq	%rbx

	/*
	 * %rdi = n                        (kept for the whole call)
	 * %rsi = m                        (kept for the whole call)
	 * %rdx = cursor over C[i][i], C[i][i-1], ...
	 * %rcx = &A[i][0]
	 * %r8  = cursor over A[i][0], A[i-1][0], ...
	 * %r9  = &C[i][i]  (diagonal cursor)
	 * %r10 = 8 bytes before C[i][0] (inner loop sentinel)
	 * %r11 = outer loop counter (rows left)
	 * %rbx = m & -8  (8-columns vector chunk)
	 * %rax = k cursor / scratch
	 * %xmm0 = alpha, %xmm1 = beta
	 */

	movq	%rdi, %r11		# outer loop counter
	movq	%rdx, %r9		# r9 = &C[0][0]
	leaq	-8(%rdx), %r10		# r10 = &C[0][0] - 8
	movq	%rsi, %rbx
	andq	$-8, %rbx		# rbx = m & -8

	testq	%r11, %r11
	jle	.Ldone

	.p2align 4
.Louter:
	movq	%r9, %rdx		# rdx = &C[i][j], walks left
	movq	%rcx, %r8		# r8  = &A[j][0], walks up

	.p2align 4
.Linner:
	/* ---- d = A[i][:] . A[j][:] ---- */
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator 0
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator 1
	xorl	%eax, %eax		# k = 0
	cmpq	%rbx, %rax
	jge	.Lvec4

	.p2align 4
.Lvec8:					# 8 columns of A per iteration
	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	(%r8,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	32(%rcx,%rax,8), %ymm5
	vmulpd	32(%r8,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$8, %rax
	cmpq	%rbx, %rax
	jl	.Lvec8

.Lvec4:
	testb	$4, %sil		# one 4-columns chunk left?
	jz	.Lsum
	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	(%r8,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$4, %rax

.Lsum:
	/* fold all accumulators into %xmm2[0] (before any 128-bit op!) */
	vaddpd	%ymm3, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	# [l0+l2, l1+l3]
	vunpckhpd	%xmm2, %xmm2, %xmm3	# xmm3[0] = l1+l3
	vaddsd	%xmm3, %xmm2, %xmm2	# xmm2[0] = vectorised sum

	/* scalar tail: k = (m & -8) .. m-1 */
	cmpq	%rsi, %rax
	jge	.Lupdate
	.p2align 4
.Lscal:
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	(%r8,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	cmpq	%rsi, %rax
	jl	.Lscal

.Lupdate:
	/* C[i][j] = beta * C[i][j] + alpha * d */
	vmulsd	(%rdx), %xmm1, %xmm3	# beta * C[i][j]
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * d
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)

	/* next j: one column left in C, one row up in A */
	subq	$8, %rdx
	leaq	0(,%rsi,8), %rax	# rax = 8*m
	subq	%rax, %r8
	cmpq	%r10, %rdx
	jg	.Linner

	/* next i */
	leaq	8(%r9,%rdi,8), %r9	# r9  = &C[i+1][i+1]
	leaq	(%r10,%rdi,8), %r10	# r10 += 8*n
	leaq	(%rcx,%rsi,8), %rcx	# rcx = &A[i+1][0]
	subq	$1, %r11
	jne	.Louter

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
