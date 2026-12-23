/*
 * atax :  y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp);
 *
 * System V AMD64:  rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n, row major: A[i*n + j]
 *
 *   for (j = 0; j < n; j++)  y[j] = 0.0;
 *   for (i = 0; i < m; i++) {
 *       tmp[i] = 0.0;
 *       for (j = 0; j < n; j++)  tmp[i] += A[i*n+j] * x[j];
 *       for (j = 0; j < n; j++)  y[j]   += A[i*n+j] * tmp[i];
 *   }
 *
 * Rules honoured:
 *   - System V calling convention, only caller-saved GPR/vector regs,
 *     no stack frame, no calls to anything else.
 *   - SSE2 / AVX / AVX2 only (no FMA, no AVX-512).
 *
 * IMPORTANT (this was a real correctness trap):
 *   A VEX-encoded scalar SSE instruction (vmovsd/vmulsd/vaddsd/...) whose
 *   destination is %xmmN zeroes the remaining 192 bits of %ymmN.
 *   Therefore a scalar tail is *never* accumulated with a scalar add into
 *   the low lane of a still-live 4-wide accumulator.  Lane 0 of %ymm7 is
 *   used as the scalar-tail accumulator and folded in with a full-width
 *   %ymm add (its other lanes stay 0).
 */

	.text
	.globl	atax
	.type	atax, @function
	.p2align	4
atax:

	/* ------------------------------------------------------------------
	 *  1)  y[0 .. n-1] = 0.0
	 * ---------------------------------------------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r8, %r11		/* r11 = write pointer into y      */
	movq	%rsi, %r10
	shrq	$2, %r10		/* r10 = n / 4  (4-wide blocks)    */
	movq	%rsi, %rax
	andq	$3, %rax		/* rax = n % 4  (scalar leftovers) */
	testq	%r10, %r10
	jz	.Lz_tail
.Lz_vec:
	vmovupd	%ymm0, (%r11)
	addq	$32, %r11
	decq	%r10
	jnz	.Lz_vec
.Lz_tail:
	testq	%rax, %rax
	jz	.Lz_done
.Lz_scal:
	vmovsd	%xmm0, (%r11)		/* memory store: registers intact  */
	addq	$8, %r11
	decq	%rax
	jnz	.Lz_scal
.Lz_done:

	/* ------------------------------------------------------------------
	 *  2)  main loop over the rows of A
	 * ---------------------------------------------------------------- */
	testq	%rdi, %rdi
	jz	.Lexit
.Lrow:

	/* --- (a) tmp[i] = sum_j A[i*n+j] * x[j] -------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0	/* 4 independent vector accumulators */
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm7, %ymm7, %ymm7	/* scalar tail acc (lane 0 only)    */
	xorl	%eax, %eax		/* byte offset inside the row       */
	movq	%rsi, %r10
	shrq	$2, %r10		/* # of complete 4-wide vectors     */
	movq	%rsi, %r11
	andq	$3, %r11		/* # of scalar elements left        */
	cmpq	$4, %r10
	jb	.Ldot_v1

.Ldot_v4:				/* 16 doubles per iteration        */
	vmovupd	(%rdx,%rax), %ymm4
	vmovupd	(%rcx,%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rdx,%rax), %ymm4
	vmovupd	32(%rcx,%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmovupd	64(%rdx,%rax), %ymm4
	vmovupd	64(%rcx,%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	96(%rdx,%rax), %ymm4
	vmovupd	96(%rcx,%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	$128, %rax
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.Ldot_v4

.Ldot_v1:				/* 4 doubles per iteration         */
	testq	%r10, %r10
	jz	.Ldot_scal
.Ldot_v1_loop:
	vmovupd	(%rdx,%rax), %ymm4
	vmovupd	(%rcx,%rax), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rax
	decq	%r10
	jnz	.Ldot_v1_loop

.Ldot_scal:				/* up to 3 scalar elements         */
	testq	%r11, %r11
	jz	.Ldot_sum
.Ldot_scal_loop:
	vmovsd	(%rdx,%rax), %xmm4
	vmovsd	(%rcx,%rax), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm4
	vaddsd	%xmm4, %xmm7, %xmm7	/* lane 0 of ymm7 ONLY            */
	addq	$8, %rax
	decq	%r11
	jnz	.Ldot_scal_loop

.Ldot_sum:				/* horizontal reduction           */
	vaddpd	%ymm7, %ymm0, %ymm0	/* fold in scalar tail (lane 0)   */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* xmm0 = tmp[i]                  */

	/* --- (b) store tmp[i] and broadcast it -------------------------- */
	vmovsd	%xmm0, (%r9)
	vbroadcastsd %xmm0, %ymm6
	addq	$8, %r9

	/* --- (c) y[j] += A[i*n+j] * tmp[i] ----------------------------- */
	xorl	%eax, %eax
	movq	%rsi, %r10
	shrq	$2, %r10
	movq	%rsi, %r11
	andq	$3, %r11
	cmpq	$4, %r10
	jb	.Lay_v1

.Lay_v4:				/* 16 doubles per iteration        */
	vmovupd	(%rdx,%rax), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	(%r8,%rax), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax)
	vmovupd	32(%rdx,%rax), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	32(%r8,%rax), %ymm4, %ymm4
	vmovupd	%ymm4, 32(%r8,%rax)
	vmovupd	64(%rdx,%rax), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	64(%r8,%rax), %ymm4, %ymm4
	vmovupd	%ymm4, 64(%r8,%rax)
	vmovupd	96(%rdx,%rax), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	96(%r8,%rax), %ymm4, %ymm4
	vmovupd	%ymm4, 96(%r8,%rax)
	addq	$128, %rax
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.Lay_v4

.Lay_v1:				/* 4 doubles per iteration         */
	testq	%r10, %r10
	jz	.Lay_scal
.Lay_v1_loop:
	vmovupd	(%rdx,%rax), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4
	vaddpd	(%r8,%rax), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%rax)
	addq	$32, %rax
	decq	%r10
	jnz	.Lay_v1_loop

.Lay_scal:				/* up to 3 scalar elements         */
	testq	%r11, %r11
	jz	.Lay_done
.Lay_scal_loop:
	vmovsd	(%rdx,%rax), %xmm4
	vmulsd	%xmm6, %xmm4, %xmm4	/* only reads xmm6 (tmp[i])       */
	vaddsd	(%r8,%rax), %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%rax)
	addq	$8, %rax
	decq	%r11
	jnz	.Lay_scal_loop

.Lay_done:
	leaq	(%rdx,%rsi,8), %rdx	/* A += n  (next row)             */
	decq	%rdi			/* i++                            */
	jnz	.Lrow

.Lexit:
	vzeroupper
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
