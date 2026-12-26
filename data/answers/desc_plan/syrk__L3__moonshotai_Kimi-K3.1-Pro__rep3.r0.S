	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the arguments and set up row strides. */
	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = m */
	movq	%rdx, %r15		/* r15 = current C row */
	movq	%rcx, %r14		/* r14 = original A base */

	movq	%rsi, %rdi
	shlq	$3, %rdi		/* rdi = A row stride, 8*m */
	movq	%r12, %rsi
	shlq	$3, %rsi		/* rsi = C row stride, 8*n */

	movq	%r14, %rdx		/* rdx = A row i */
	xorl	%ebx, %ebx		/* i = 0 */

.Louter_loop:
	xorl	%ebp, %ebp		/* j = 0 */
	movq	%r14, %rcx		/* rcx = A row j, initially row 0 */
	movq	%r15, %r11		/* r11 = &C[i,0] */

.Linner_loop:
	/* Compute dot(A row i, A row j). */
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5

	movq	%rdx, %r8
	movq	%rcx, %r9
	xorl	%r10d, %r10d		/* k = 0 */

.Lloop_16:
	movq	%r13, %rax
	subq	%r10, %rax
	cmpq	$16, %rax
	jb	.Lloop_4_test

	vmovupd	0(%r8), %ymm6
	vmovupd	0(%r9), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	32(%r8), %ymm6
	vmovupd	32(%r9), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	vmovupd	64(%r8), %ymm6
	vmovupd	64(%r9), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	vmovupd	96(%r8), %ymm6
	vmovupd	96(%r9), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5

	addq	$16, %r10
	addq	$128, %r8
	addq	$128, %r9
	jmp	.Lloop_16

.Lloop_4_test:
	movq	%r13, %rax
	subq	%r10, %rax
	cmpq	$4, %rax
	jb	.Lreduce

	vmovupd	0(%r8), %ymm6
	vmovupd	0(%r9), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	addq	$4, %r10
	addq	$32, %r8
	addq	$32, %r9
	jmp	.Lloop_4_test

.Lreduce:
	/* Combine the accumulators, then reduce four doubles to one. */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vextractf128 $1, %ymm2, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2

.Lscalar_tail:
	cmpq	%r13, %r10
	jae	.Ldot_done

	vmovsd	(%r8), %xmm6
	vmulsd	(%r9), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2

	incq	%r10
	addq	$8, %r8
	addq	$8, %r9
	jmp	.Lscalar_tail

.Ldot_done:
	/* C[i,j] = alpha * dot + beta * C[i,j]. */
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r11), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11)

	/* Advance to the next element of the lower triangle. */
	incq	%rbp
	addq	%rdi, %rcx
	addq	$8, %r11
	cmpq	%rbx, %rbp
	jbe	.Linner_loop

	/* Advance to the next row. */
	addq	%rsi, %r15
	addq	%rdi, %rdx
	incq	%rbx
	cmpq	%r12, %rbx
	jb	.Louter_loop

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
