	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the arguments and loop-invariant values. */
	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14		/* r14 = current A row */
	movq	%rcx, %r15		/* r15 = s */
	movq	%r8, %rbx		/* rbx = q */
	movq	16(%rbp), %r10		/* r10 = r; r9 already holds p */

	movq	%r12, %rdi
	shlq	$3, %rdi		/* rdi = row stride in bytes */

	movq	%r12, %r8
	andq	$-4, %r8		/* r8 = m rounded down to a multiple of 4 */

	/* Initialize all elements of s to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r11d, %r11d		/* j = 0 */

.Lzero_vector_loop:
	cmpq	%r8, %r11
	jge	.Lzero_scalar_loop
	vmovupd	%ymm0, (%r15,%r11,8)
	addq	$4, %r11
	jmp	.Lzero_vector_loop

.Lzero_scalar_loop:
	cmpq	%r12, %r11
	jge	.Lzero_done
	vmovsd	%xmm0, (%r15,%r11,8)
	incq	%r11
	jmp	.Lzero_scalar_loop

.Lzero_done:
	xorl	%ecx, %ecx		/* i = 0 */

.Louter_loop:
	cmpq	%r13, %rcx
	jge	.Lfinished

	vxorpd	%ymm0, %ymm0, %ymm0	/* Four-lane q accumulator */
	vbroadcastsd	(%r10,%rcx,8), %ymm1	/* r[i], also in low xmm1 */
	xorl	%r11d, %r11d		/* j = 0 */

.Lrow_vector_loop:
	cmpq	%r8, %r11
	jge	.Lreduce_q

	/* Load A[i,j..j+3] once and use it for both outputs. */
	vmovupd	(%r14,%r11,8), %ymm2

	vmovupd	(%r9,%r11,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	vmulpd	%ymm1, %ymm2, %ymm3
	vmovupd	(%r15,%r11,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%r11,8)

	addq	$4, %r11
	jmp	.Lrow_vector_loop

.Lreduce_q:
	/* Sum the four accumulator lanes into the low element of xmm0. */
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

.Lrow_scalar_loop:
	cmpq	%r12, %r11
	jge	.Lrow_done

	vmovsd	(%r14,%r11,8), %xmm2	/* A[i,j] */

	vmulsd	(%r9,%r11,8), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0	/* q[i] += A[i,j] * p[j] */

	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	(%r15,%r11,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%r11,8)	/* s[j] += A[i,j] * r[i] */

	incq	%r11
	jmp	.Lrow_scalar_loop

.Lrow_done:
	vmovsd	%xmm0, (%rbx,%rcx,8)	/* Store q[i] */
	addq	%rdi, %r14		/* Advance to the next row of A */
	incq	%rcx
	jmp	.Louter_loop

.Lfinished:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
