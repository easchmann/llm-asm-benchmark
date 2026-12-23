/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n row-major.  tmp[i] = sum_j A[i][j]*x[j]
 * y[j] = sum_i A[i][j]*tmp[i]
 *
 * AVX/AVX2 only (no AVX-512, no FMA).
 */

	.text
	.globl	atax
	.type	atax, @function
	.align	16
atax:
	pushq	%rbx
	pushq	%rbp

	testq	%rdi, %rdi		/* m <= 0 ? */
	jle	.Ldone
	testq	%rsi, %rsi		/* n <= 0 ? */
	jle	.Ldone

	movq	%rsi, %r10
	andq	$-4, %r10		/* r10 = n & ~3  */
	movq	%rsi, %rbp
	andq	$-8, %rbp		/* rbp = n & ~7  */

/* ---------------------------------------------------------------
 * y[0..n-1] = 0
 * --------------------------------------------------------------- */
	vxorpd	%xmm0, %xmm0, %xmm0	/* VEX form clears ymm0 upper half */
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jge	.Lzero_tail
	.align	16
.Lzero_vec:
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lzero_vec
.Lzero_tail:
	cmpq	%rsi, %rax
	jge	.Lzero_done
	.align	16
.Lzero_scal:
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lzero_scal
.Lzero_done:

/* ---------------------------------------------------------------
 * row loop
 *   r11 = &A[i*n]
 *   rbx = i
 * --------------------------------------------------------------- */
	movq	%rdx, %r11
	xorq	%rbx, %rbx
	.align	16
.Lrow:

/* ---- pass 1: t = tmp[i] = dot(A[i][*], x[*]) ---- */
	vxorpd	%xmm1, %xmm1, %xmm1	/* acc0 (ymm1) */
	vxorpd	%xmm2, %xmm2, %xmm2	/* acc1 (ymm2) */
	xorq	%rax, %rax

	cmpq	%rbp, %rax
	jge	.Ldot4
	.align	16
.Ldot8:
	vmovupd	(%r11,%rax,8), %ymm3
	vmovupd	32(%r11,%rax,8), %ymm4
	vmulpd	(%rcx,%rax,8), %ymm3, %ymm3
	vmulpd	32(%rcx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$8, %rax
	cmpq	%rbp, %rax
	jl	.Ldot8
.Ldot4:
	vaddpd	%ymm2, %ymm1, %ymm1

	cmpq	%r10, %rax
	jge	.Ldot_hsum
	.align	16
.Ldot4l:
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	(%rcx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Ldot4l

.Ldot_hsum:
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1	/* xmm1[0] = partial dot */

	cmpq	%rsi, %rax
	jge	.Ldot_done
	.align	16
.Ldot1l:
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%rcx,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	incq	%rax
	cmpq	%rsi, %rax
	jl	.Ldot1l
.Ldot_done:
	vmovsd	%xmm1, (%r9,%rbx,8)		/* tmp[i] = t */
	vbroadcastsd %xmm1, %ymm0		/* ymm0 = {t,t,t,t} */

/* ---- pass 2: y[j] += A[i][j] * t ---- */
	xorq	%rax, %rax
	cmpq	%rbp, %rax
	jge	.Lupd4
	.align	16
.Lupd8:
	vmovupd	(%r11,%rax,8), %ymm3
	vmovupd	32(%r11,%rax,8), %ymm4
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vaddpd	(%r8,%rax,8), %ymm3, %ymm3
	vaddpd	32(%r8,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm3, (%r8,%rax,8)
	vmovupd	%ymm4, 32(%r8,%rax,8)
	addq	$8, %rax
	cmpq	%rbp, %rax
	jl	.Lupd8
.Lupd4:
	cmpq	%r10, %rax
	jge	.Lupd1
	.align	16
.Lupd4l:
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	(%r8,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jl	.Lupd4l
.Lupd1:
	cmpq	%rsi, %rax
	jge	.Lrow_next
	.align	16
.Lupd1l:
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	(%r8,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rax,8)
	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lupd1l

.Lrow_next:
	leaq	(%r11,%rsi,8), %r11		/* advance to next row */
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lrow

.Ldone:
	vzeroupper
	popq	%rbp
	popq	%rbx
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
