	.text
	.globl bicg
	.type bicg, @function
bicg:
	/* Load the seventh argument before changing the stack pointer. */
	movq	8(%rsp), %r10		/* r */

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* current A row */
	movq	%rcx, %r15		/* s */
	movq	%r8,  %rbx		/* q */
	movq	%r9,  %rbp		/* p */

	movq	%r12, %r11
	shlq	$3, %r11		/* row stride = 8*m */

	movq	%r12, %rdi
	andq	$-4, %rdi		/* m4 = m rounded down to a multiple of 4 */

	/* Initialize s[0..m-1] to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%ecx, %ecx		/* j = 0 */

.Ls_zero_vector:
	cmpq	%rdi, %rcx
	jae	.Ls_zero_scalar
	vmovupd	%ymm0, (%r15,%rcx,8)
	addq	$4, %rcx
	jmp	.Ls_zero_vector

.Ls_zero_scalar:
	cmpq	%r12, %rcx
	jae	.Ls_zero_done
	vmovsd	%xmm0, (%r15,%rcx,8)
	incq	%rcx
	jmp	.Ls_zero_scalar

.Ls_zero_done:
	xorl	%esi, %esi		/* i = 0 */

.Lrow_loop:
	cmpq	%r13, %rsi
	jae	.Ldone

	/* Broadcast r[i]; its low lane is also used by the scalar tail. */
	vbroadcastsd	(%r10,%rsi,8), %ymm3

	vxorpd	%ymm0, %ymm0, %ymm0	/* four-lane q accumulator */
	xorl	%ecx, %ecx		/* j = 0 */

.Lcolumn_vector:
	cmpq	%rdi, %rcx
	jae	.Lreduce_q

	vmovupd	(%r14,%rcx,8), %ymm1	/* A[i,j..j+3] */
	vmovupd	(%rbp,%rcx,8), %ymm2	/* p[j..j+3] */

	/* Accumulate this row's contribution to q[i]. */
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* Update s[j..j+3] using the same A values. */
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%r15,%rcx,8), %ymm4
	vaddpd	%ymm1, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%rcx,8)

	addq	$4, %rcx
	jmp	.Lcolumn_vector

.Lreduce_q:
	/* Reduce the four q partial sums to the low lane of xmm0. */
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

.Lcolumn_scalar:
	cmpq	%r12, %rcx
	jae	.Lstore_q

	vmovsd	(%r14,%rcx,8), %xmm1	/* A[i,j] */

	/* q[i] += A[i,j] * p[j] */
	vmulsd	(%rbp,%rcx,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	/* s[j] += A[i,j] * r[i] */
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	(%r15,%rcx,8), %xmm4
	vaddsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%rcx,8)

	incq	%rcx
	jmp	.Lcolumn_scalar

.Lstore_q:
	vmovsd	%xmm0, (%rbx,%rsi,8)

	addq	%r11, %r14		/* advance to the next row of A */
	incq	%rsi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
