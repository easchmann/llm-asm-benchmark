/* mvt: x1 = x1 + A*y_1 ; x2 = x2 + A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 * A is n x n, row-major. rbp/rbx/r12-r15 preserved.
 */
	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12
	andq	$-16, %r12		/* r12 = n rounded down to 16 (main loop bound) */
	movq	%rdi, %r13
	andq	$-4, %r13		/* r13 = n rounded down to 4  (vector tail bound) */
	leaq	0(,%rdi,8), %r11	/* r11 = row stride in bytes = n*8   */
	movq	%r9, %rbx		/* rbx = pointer to current row of A */
	xorl	%r10d, %r10d		/* r10 = i = 0 */

.Louter:
	/* ymm4 = y2[i] broadcast to all 4 lanes */
	vbroadcastsd (%r8,%r10,8), %ymm4

	/* dot-product accumulators for x1[i] */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%eax, %eax		/* rax = j = 0 */

	cmpq	%r12, %rax
	jge	.Lvec4

	/* ---- main loop: 16 columns per iteration ---- */
	.p2align 4
.Lloop16:
	vmovupd	0(%rbx,%rax,8), %ymm5		/* A[i][j..j+3]	   */
	vmulpd	0(%rcx,%rax,8), %ymm5, %ymm6	/* * y1[j..]	   */
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm5, %ymm6		/* * y2[i]	   */
	vaddpd	0(%rdx,%rax,8), %ymm6, %ymm6	/* + x2[j..]	   */
	vmovupd	%ymm6, 0(%rdx,%rax,8)

	vmovupd	32(%rbx,%rax,8), %ymm5
	vmulpd	32(%rcx,%rax,8), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm5, %ymm6
	vaddpd	32(%rdx,%rax,8), %ymm6, %ymm6
	vmovupd	%ymm6, 32(%rdx,%rax,8)

	vmovupd	64(%rbx,%rax,8), %ymm5
	vmulpd	64(%rcx,%rax,8), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmulpd	%ymm4, %ymm5, %ymm6
	vaddpd	64(%rdx,%rax,8), %ymm6, %ymm6
	vmovupd	%ymm6, 64(%rdx,%rax,8)

	vmovupd	96(%rbx,%rax,8), %ymm5
	vmulpd	96(%rcx,%rax,8), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	vmulpd	%ymm4, %ymm5, %ymm6
	vaddpd	96(%rdx,%rax,8), %ymm6, %ymm6
	vmovupd	%ymm6, 96(%rdx,%rax,8)

	addq	$16, %rax
	cmpq	%r12, %rax
	jl	.Lloop16

	/* ---- vector tail: 4 columns per iteration ---- */
.Lvec4:
	cmpq	%r13, %rax
	jge	.Lscalar
	.p2align 4
.Lloop4:
	vmovupd	0(%rbx,%rax,8), %ymm5
	vmulpd	0(%rcx,%rax,8), %ymm5, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm5, %ymm6
	vaddpd	0(%rdx,%rax,8), %ymm6, %ymm6
	vmovupd	%ymm6, 0(%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%r13, %rax
	jl	.Lloop4

	/* ---- scalar tail: remaining 0..3 columns ---- */
.Lscalar:
	cmpq	%rdi, %rax
	jge	.Lreduce
.Lscalar_loop:
	vmovsd	0(%rbx,%rax,8), %xmm5
	vmulsd	0(%rcx,%rax,8), %xmm5, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0		/* accumulate in lane 0 */
	vmulsd	%xmm4, %xmm5, %xmm6
	vaddsd	0(%rdx,%rax,8), %xmm6, %xmm6
	vmovsd	%xmm6, 0(%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lscalar_loop

	/* ---- horizontal sum of accumulators, add into x1[i] ---- */
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		/* 128-bit: 2 lanes	   */
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		/* scalar total		   */
	vaddsd	0(%rsi,%r10,8), %xmm0, %xmm0	/* x1[i] += sum	   */
	vmovsd	%xmm0, 0(%rsi,%r10,8)

	incq	%r10
	addq	%r11, %rbx			/* advance to next row of A */
	cmpq	%rdi, %r10
	jl	.Louter

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
