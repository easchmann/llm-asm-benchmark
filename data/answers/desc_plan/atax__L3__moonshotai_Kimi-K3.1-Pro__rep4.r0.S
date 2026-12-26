	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve arguments in callee-saved registers. */
	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14		/* r14 = A */
	movq	%rcx, %r15		/* r15 = x */
	movq	%r8,  %rbx		/* rbx = y */
	movq	%r9,  %rbp		/* rbp = tmp */

	movq	%r13, %rsi
	shlq	$3, %rsi		/* rsi = row stride = 8*n */
	movq	%r13, %rdi
	andq	$-4, %rdi		/* rdi = n4 = n rounded down to 4 */

	/*
	 * Phase 1: tmp[i] = sum_j A[i*n+j] * x[j].
	 */
	movq	%r14, %r10		/* current matrix row */
	xorl	%r11d, %r11d		/* i = 0 */

.Lphase1_rows:
	vxorpd	%ymm0, %ymm0, %ymm0	/* four-lane dot-product accumulator */
	xorl	%ecx, %ecx		/* j = 0 */

.Lphase1_vector:
	cmpq	%rdi, %rcx
	jae	.Lphase1_reduce

	vmovupd	(%r10,%rcx,8), %ymm1
	vmovupd	(%r15,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	jmp	.Lphase1_vector

.Lphase1_reduce:
	/* Add the high 128-bit half to the low half. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	/* Add the two remaining scalar lanes. */
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lphase1_tail:
	cmpq	%r13, %rcx
	jae	.Lphase1_store

	vmovsd	(%r10,%rcx,8), %xmm1
	vmulsd	(%r15,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rcx
	jmp	.Lphase1_tail

.Lphase1_store:
	vmovsd	%xmm0, (%rbp,%r11,8)
	incq	%r11
	addq	%rsi, %r10
	cmpq	%r12, %r11
	jl	.Lphase1_rows

	/*
	 * Phase 2: y[j] = sum_i A[i*n+j] * tmp[i].
	 * Initialize y from matrix row 0 without reading its old contents.
	 */
	movq	%r14, %r10
	vbroadcastsd	(%rbp), %ymm0
	xorl	%ecx, %ecx

.Lphase2_init_vector:
	cmpq	%rdi, %rcx
	jae	.Lphase2_init_tail

	vmovupd	(%r10,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rcx,8)

	addq	$4, %rcx
	jmp	.Lphase2_init_vector

.Lphase2_init_tail:
	cmpq	%r13, %rcx
	jae	.Lphase2_init_done

	vmovsd	(%r10,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rcx,8)

	incq	%rcx
	jmp	.Lphase2_init_tail

.Lphase2_init_done:
	addq	%rsi, %r10		/* advance to matrix row 1 */
	movq	$1, %r11		/* i = 1 */
	cmpq	%r12, %r11
	jge	.Ldone

	/* Accumulate matrix rows 1 through m-1 into y. */
.Lphase2_rows:
	vbroadcastsd	(%rbp,%r11,8), %ymm0
	xorl	%ecx, %ecx

.Lphase2_vector:
	cmpq	%rdi, %rcx
	jae	.Lphase2_tail

	vmovupd	(%r10,%rcx,8), %ymm1
	vmovupd	(%rbx,%rcx,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rcx,8)

	addq	$4, %rcx
	jmp	.Lphase2_vector

.Lphase2_tail:
	cmpq	%r13, %rcx
	jae	.Lphase2_next_row

	vmovsd	(%r10,%rcx,8), %xmm1
	vmovsd	(%rbx,%rcx,8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rcx,8)

	incq	%rcx
	jmp	.Lphase2_tail

.Lphase2_next_row:
	incq	%r11
	addq	%rsi, %r10
	cmpq	%r12, %r11
	jl	.Lphase2_rows

.Ldone:
	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
