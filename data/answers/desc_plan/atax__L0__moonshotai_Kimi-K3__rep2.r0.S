	.text
	.p2align 4
	.globl	atax
	.type	atax, @function
/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V arguments:
 *   rdi = m        rsi = n        rdx = A
 *   rcx = x        r8  = y        r9  = tmp
 *
 * Register use inside (no callee-saved registers are touched,
 * no stack frame, no calls):
 *   rax = nv = n & -4      bound of every 4-wide vector loop
 *   r10 = pointer to current A row, advanced by 8*n bytes per row
 *   r9  = &tmp[i], advanced by 8 bytes per row
 *   rdi = row counter (m down to 1)
 *   r11 = j (element index)
 *   rsi, rdx, rcx, r8 unchanged
 *
 * ymm0 = dot-product accumulator, then scalar tmp[i] in xmm0[63:0]
 * ymm1 = zero vector in phase 1, then load/multiply scratch
 * ymm3 = broadcast tmp[i]; xmm3[63:0] is the scalar tail multiplier
 */
atax:
	/* nv = n rounded down to a multiple of 4 */
	movq	%rsi, %rax
	andq	$-4, %rax

	/* ---------------- y[0..n-1] = 0.0 ---------------- */
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%r11d, %r11d			/* j = 0 */
.Lzero_vec_test:				/* zero-trip safe when n < 4 */
	cmpq	%rax, %r11
	jge	.Lzero_tail_test
	vmovupd	%ymm1, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Lzero_vec_test
.Lzero_tail_test:				/* runs n - nv times (0..3) */
	cmpq	%rsi, %r11
	jge	.Lzero_done
	vmovsd	%xmm1, (%r8,%r11,8)
	incq	%r11
	jmp	.Lzero_tail_test
.Lzero_done:

	/* ---------------- outer loop over rows ---------------- */
	movq	%rdx, %r10			/* r10 = &A[0*n]; r9 = &tmp[0] */
.Lrow_loop:					/* runs exactly m times (m >= 1) */

	/* ---- tmp[i] = dot(A[i*n .. i*n+n-1], x) ---- */
	vxorpd	%ymm0, %ymm0, %ymm0		/* four lane accumulators */
	xorl	%r11d, %r11d			/* j = 0 */
.Ldot_vec_test:
	cmpq	%rax, %r11
	jge	.Ldot_reduce
	vmovupd	(%r10,%r11,8), %ymm1		/* A[i*n + j .. j+3] */
	vmulpd	(%rcx,%r11,8), %ymm1, %ymm1	/* * x[j .. j+3] */
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Ldot_vec_test
.Ldot_reduce:
	/* fold the four lane sums into xmm0[63:0] */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		/* two partial sums left */
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		/* xmm0[63:0] = partial dot */
.Ldot_tail_test:				/* scalar remainder, 0..3 iters */
	cmpq	%rsi, %r11
	jge	.Ldot_store
	vmovsd	(%r10,%r11,8), %xmm1
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Ldot_tail_test
.Ldot_store:
	vmovsd	%xmm0, (%r9)			/* tmp[i] = dot */

	/* ---- y[j] += A[i*n + j] * tmp[i] ---- */
	vbroadcastsd %xmm0, %ymm3		/* AVX2 register-form broadcast */
	xorl	%r11d, %r11d			/* j = 0 */
.Ly_vec_test:
	cmpq	%rax, %r11
	jge	.Ly_tail_test
	vmovupd	(%r10,%r11,8), %ymm1		/* A row slice */
	vmulpd	%ymm3, %ymm1, %ymm1		/* * tmp[i] */
	vaddpd	(%r8,%r11,8), %ymm1, %ymm1	/* += y slice */
	vmovupd	%ymm1, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Ly_vec_test
.Ly_tail_test:					/* scalar remainder, 0..3 iters */
	cmpq	%rsi, %r11
	jge	.Lrow_next
	vmovsd	(%r10,%r11,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1		/* xmm3[63:0] = tmp[i] */
	vaddsd	(%r8,%r11,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r11,8)
	incq	%r11
	jmp	.Ly_tail_test
.Lrow_next:
	leaq	(%r10,%rsi,8), %r10		/* advance to next A row */
	addq	$8, %r9				/* advance to next tmp element */
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper				/* avoid SSE/AVX transition penalty */
	ret
	.size	atax, .-atax

	.section .note.GNU-stack,"",@progbits
