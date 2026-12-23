/* avg3_sweeps: reps rounds of two-stage three-point averaging.
 *
 * void avg3_sweeps(double *w, long reps, double *u, long len)
 *   rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * Each round:
 *   w[i] = (u[i-1] + u[i] + u[i+1]) / 3   for 1 <= i <= len-2
 *   u[i] = (w[i-1] + w[i] + w[i+1]) / 3   for 1 <= i <= len-2
 * Elements 0 and len-1 of both arrays are never written.
 *
 * Uses AVX (4 doubles/vector) with scalar cleanup.
 */

	.text
	.globl	avg3_sweeps
	.type	avg3_sweeps, @function

avg3_sweeps:
	vbroadcastsd	.LC3(%rip), %ymm3	/* ymm3 = {3.0, 3.0, 3.0, 3.0} */
	leaq	-2(%rcx), %r8			/* r8 = len - 2 (last interior index) */
	leaq	-5(%rcx), %r9			/* r9 = len - 5 (last vector start i) */

.Lrep_loop:
/* ---- Stage 1: w[i] = (u[i-1] + u[i] + u[i+1]) / 3 ---- */
	movq	$1, %rax			/* i = 1 */

.Lw_vec:
	cmpq	%r9, %rax			/* i > len-5 ? then tail */
	jg	.Lw_scalar
	vmovupd	-8(%rdx,%rax,8), %ymm0		/* u[i-1 .. i+2] */
	vmovupd	(%rdx,%rax,8), %ymm1		/* u[i   .. i+3] */
	vmovupd	8(%rdx,%rax,8), %ymm2		/* u[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0		/* divide by 3.0 */
	vmovupd	%ymm0, (%rdi,%rax,8)		/* w[i .. i+3] */
	addq	$4, %rax
	jmp	.Lw_vec

.Lw_scalar:
	cmpq	%r8, %rax			/* i > len-2 ? done */
	jg	.Lw_done
	vmovsd	-8(%rdx,%rax,8), %xmm0		/* u[i-1] */
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0	/* + u[i] */
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0	/* + u[i+1] */
	vdivsd	%xmm3, %xmm0, %xmm0		/* / 3.0 */
	vmovsd	%xmm0, (%rdi,%rax,8)		/* w[i] */
	incq	%rax
	jmp	.Lw_scalar
.Lw_done:

/* ---- Stage 2: u[i] = (w[i-1] + w[i] + w[i+1]) / 3 ---- */
	movq	$1, %rax			/* i = 1 */

.Lu_vec:
	cmpq	%r9, %rax			/* i > len-5 ? then tail */
	jg	.Lu_scalar
	vmovupd	-8(%rdi,%rax,8), %ymm0		/* w[i-1 .. i+2] */
	vmovupd	(%rdi,%rax,8), %ymm1		/* w[i   .. i+3] */
	vmovupd	8(%rdi,%rax,8), %ymm2		/* w[i+1 .. i+4] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0		/* divide by 3.0 */
	vmovupd	%ymm0, (%rdx,%rax,8)		/* u[i .. i+3] */
	addq	$4, %rax
	jmp	.Lu_vec

.Lu_scalar:
	cmpq	%r8, %rax			/* i > len-2 ? done */
	jg	.Lu_done
	vmovsd	-8(%rdi,%rax,8), %xmm0		/* w[i-1] */
	vaddsd	(%rdi,%rax,8), %xmm0, %xmm0	/* + w[i] */
	vaddsd	8(%rdi,%rax,8), %xmm0, %xmm0	/* + w[i+1] */
	vdivsd	%xmm3, %xmm0, %xmm0		/* / 3.0 */
	vmovsd	%xmm0, (%rdx,%rax,8)		/* u[i] */
	incq	%rax
	jmp	.Lu_scalar
.Lu_done:

	decq	%rsi				/* --reps */
	jnz	.Lrep_loop

	vzeroupper
	ret

	.size	avg3_sweeps, .-avg3_sweeps

	.section	.rodata.cst8, "aM", @progbits, 8
	.align	8
.LC3:
	.double	3.0

	.section	.note.GNU-stack, "", @progbits
