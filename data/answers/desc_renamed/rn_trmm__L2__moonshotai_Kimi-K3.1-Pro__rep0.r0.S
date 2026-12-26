	.text
	.globl	tri_left_apply
	.type	tri_left_apply, @function
	.p2align	4

tri_left_apply:
	/*
	 * Arguments:
	 *   rdi  = X
	 *   rsi  = cols
	 *   rdx  = L
	 *   xmm0 = factor
	 *   rcx  = dim
	 *
	 * Process one X column at a time, computing output rows from top to
	 * bottom.  Output row i depends only on original rows i,...,dim-1;
	 * rows below i have not yet been overwritten.
	 */
	pushq	%r12
	pushq	%r13

	movq	%rcx, %r10
	salq	$3, %r10		/* r10 = dim * sizeof(double) */

.Lcolumn_loop:
	movq	%rdx, %r9		/* current L column base */
	xorl	%r11d, %r11d		/* current row offset, in bytes */
	movq	%rcx, %r12		/* rows remaining in this X column */

.Lrow_loop:
	vmovsd	(%rdi,%r11), %xmm1	/* diagonal contribution: X[i,j] */
	leaq	8(%r11), %rax		/* byte offset of row i+1 */
	leaq	-1(%r12), %r13		/* n = dim-i-1 */

	cmpq	$4, %r13
	jb	.Lscalar_tail

	/* Four-lane dot product of L[i+1:dim,i] and X[i+1:dim,j]. */
	vxorpd	%ymm2, %ymm2, %ymm2
	cmpq	$16, %r13
	jb	.Lvector_four_loop

	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6

	.p2align	4
.Lvector_sixteen_loop:
	vmovupd	0(%r9,%rax), %ymm3
	vmulpd	0(%rdi,%rax), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	vmovupd	32(%r9,%rax), %ymm3
	vmulpd	32(%rdi,%rax), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4

	vmovupd	64(%r9,%rax), %ymm3
	vmulpd	64(%rdi,%rax), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5

	vmovupd	96(%r9,%rax), %ymm3
	vmulpd	96(%rdi,%rax), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm6, %ymm6

	addq	$128, %rax
	subq	$16, %r13
	cmpq	$16, %r13
	jae	.Lvector_sixteen_loop

	vaddpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm2, %ymm2
	vaddpd	%ymm6, %ymm2, %ymm2

	.p2align	4
.Lvector_four_loop:
	cmpq	$4, %r13
	jb	.Lreduce_vector

	vmovupd	(%r9,%rax), %ymm3
	vmulpd	(%rdi,%rax), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$32, %rax
	subq	$4, %r13
	jmp	.Lvector_four_loop

.Lreduce_vector:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

.Lscalar_tail:
	testq	%r13, %r13
	jz	.Lstore_result

	.p2align	4
.Lscalar_loop:
	vmovsd	(%r9,%rax), %xmm2
	vmulsd	(%rdi,%rax), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	addq	$8, %rax
	decq	%r13
	jnz	.Lscalar_loop

.Lstore_result:
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%r11)

	addq	$8, %r11		/* next output row */
	addq	%r10, %r9		/* next column of L */
	decq	%r12
	jnz	.Lrow_loop

	addq	%r10, %rdi		/* next column of X */
	decq	%rsi
	jnz	.Lcolumn_loop

	vzeroupper
	popq	%r13
	popq	%r12
	ret

	.size	tri_left_apply, .-tri_left_apply
	.section	.note.GNU-stack,"",@progbits
