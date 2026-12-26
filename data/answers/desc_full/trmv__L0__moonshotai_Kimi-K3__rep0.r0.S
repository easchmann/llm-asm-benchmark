/* trmv: lower-triangular matrix-vector product
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n
 *   rsi = L   (row-major n x n, only j <= i valid)
 *   rdx = x
 *   rcx = y
 *
 * System V AMD64, GNU as, AT&T syntax.  Uses AVX (ymm), no calls.
 */
	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	movq	%rdi, %r12		/* r12 = n                       */
	movq	%rsi, %rbx		/* rbx = &L[i*n] (row pointer)   */
	leaq	(,%rdi,8), %r13		/* r13 = row stride in bytes     */
	testq	%r12, %r12
	jle	.Ldone
	xorq	%r9, %r9		/* r9  = i = 0                   */

.Lrow_loop:
	leaq	1(%r9), %r8		/* r8  = row length len = i+1    */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator 0 */
	vxorpd	%ymm1, %ymm1, %ymm1	/* accumulator 1 */
	xorq	%r10, %r10		/* r10 = j = 0 */

	/* process 8 elements per iteration */
	movq	%r8, %r11
	andq	$-8, %r11		/* r11 = len rounded down to 8   */
	jmp	.Lblk8_test
.Lblk8:
	vmovupd	(%rbx,%r10,8), %ymm2
	vmulpd	(%rdx,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%rbx,%r10,8), %ymm3
	vmulpd	32(%rdx,%r10,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %r10
.Lblk8_test:
	cmpq	%r11, %r10
	jb	.Lblk8

	/* one 4-element block if (len % 8) >= 4 */
	testq	$4, %r8
	je	.Lno_blk4
	vmovupd	(%rbx,%r10,8), %ymm2
	vmulpd	(%rdx,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r10
.Lno_blk4:

	/* horizontal reduction of ymm1 + ymm0 into xmm0 (low 64 bits) */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* scalar tail (0..3 elements) */
	cmpq	%r8, %r10
	jae	.Lstore
.Ltail:
	vmovsd	(%rbx,%r10,8), %xmm2
	vmulsd	(%rdx,%r10,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r10
	cmpq	%r8, %r10
	jb	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rcx,%r9,8)	/* y[i] = sum */
	addq	%r13, %rbx		/* advance to next row of L */
	incq	%r9
	cmpq	%r12, %r9
	jb	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
