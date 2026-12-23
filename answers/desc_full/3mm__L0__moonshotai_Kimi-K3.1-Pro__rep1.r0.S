	.text
	.globl	mm3
	.type	mm3, @function
	.p2align 4

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	/* Preserve the dimensions in callee-saved registers. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8,  %rbx		/* nm */

	/* Local pointer slots. */
	movq	%r9, -48(%rbp)		/* E */
	movq	16(%rbp), %rax
	movq	%rax, -56(%rbp)		/* A */
	movq	24(%rbp), %rax
	movq	%rax, -64(%rbp)		/* B */
	movq	32(%rbp), %rax
	movq	%rax, -72(%rbp)		/* F */
	movq	40(%rbp), %rax
	movq	%rax, -80(%rbp)		/* C */
	movq	48(%rbp), %rax
	movq	%rax, -88(%rbp)		/* D */
	movq	56(%rbp), %rax
	movq	%rax, -96(%rbp)		/* G */

	vxorpd	%ymm0, %ymm0, %ymm0

	/*
	 * E = A * B.
	 *
	 * rdi = current E row, rsi = current A element, r8 = nj * 8.
	 * Each output row is zeroed, then updated in k order.  Updating in
	 * k order also lets the four-column loop use contiguous B vectors.
	 */
	movq	-48(%rbp), %rdi
	movq	-56(%rbp), %rsi
	movq	%r13, %r8
	shlq	$3, %r8
	xorl	%ecx, %ecx

.L_e_row:
	movq	%rdi, %rax
	movq	%r13, %r10

.L_e_zero_vector:
	cmpq	$4, %r10
	jb	.L_e_zero_scalar
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r10
	jmp	.L_e_zero_vector

.L_e_zero_scalar:
	testq	%r10, %r10
	jz	.L_e_zero_done
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r10
	jmp	.L_e_zero_scalar

.L_e_zero_done:
	movq	-64(%rbp), %rdx		/* current B row */
	movq	%r14, %r11		/* nk iterations */

.L_e_k:
	vbroadcastsd (%rsi), %ymm1
	addq	$8, %rsi

	movq	%rdx, %rax		/* B element */
	movq	%rdi, %r9		/* E element */
	movq	%r13, %r10		/* columns remaining */

.L_e_vector:
	cmpq	$4, %r10
	jb	.L_e_scalar
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r9), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9)
	addq	$32, %rax
	addq	$32, %r9
	subq	$4, %r10
	jmp	.L_e_vector

.L_e_scalar:
	testq	%r10, %r10
	jz	.L_e_k_done
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r9), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9)
	addq	$8, %rax
	addq	$8, %r9
	decq	%r10
	jmp	.L_e_scalar

.L_e_k_done:
	addq	%r8, %rdx
	decq	%r11
	jnz	.L_e_k

	addq	%r8, %rdi
	incq	%rcx
	cmpq	%r12, %rcx
	jb	.L_e_row

	/*
	 * F = C * D.
	 *
	 * There are nj rows, nl columns, and nm reduction elements.
	 */
	movq	-72(%rbp), %rdi		/* current F row */
	movq	-80(%rbp), %rsi		/* current C element */
	movq	%r15, %r8
	shlq	$3, %r8			/* nl * 8 */
	xorl	%ecx, %ecx

.L_f_row:
	movq	%rdi, %rax
	movq	%r15, %r10

.L_f_zero_vector:
	cmpq	$4, %r10
	jb	.L_f_zero_scalar
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r10
	jmp	.L_f_zero_vector

.L_f_zero_scalar:
	testq	%r10, %r10
	jz	.L_f_zero_done
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r10
	jmp	.L_f_zero_scalar

.L_f_zero_done:
	movq	-88(%rbp), %rdx		/* current D row */
	movq	%rbx, %r11		/* nm iterations */

.L_f_k:
	vbroadcastsd (%rsi), %ymm1
	addq	$8, %rsi

	movq	%rdx, %rax
	movq	%rdi, %r9
	movq	%r15, %r10

.L_f_vector:
	cmpq	$4, %r10
	jb	.L_f_scalar
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r9), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9)
	addq	$32, %rax
	addq	$32, %r9
	subq	$4, %r10
	jmp	.L_f_vector

.L_f_scalar:
	testq	%r10, %r10
	jz	.L_f_k_done
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r9), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9)
	addq	$8, %rax
	addq	$8, %r9
	decq	%r10
	jmp	.L_f_scalar

.L_f_k_done:
	addq	%r8, %rdx
	decq	%r11
	jnz	.L_f_k

	addq	%r8, %rdi
	incq	%rcx
	cmpq	%r13, %rcx
	jb	.L_f_row

	/*
	 * G = E * F.
	 *
	 * There are ni rows, nl columns, and nj reduction elements.
	 */
	movq	-96(%rbp), %rdi		/* current G row */
	movq	-48(%rbp), %rsi		/* current E element */
	movq	%r15, %r8
	shlq	$3, %r8
	xorl	%ecx, %ecx

.L_g_row:
	movq	%rdi, %rax
	movq	%r15, %r10

.L_g_zero_vector:
	cmpq	$4, %r10
	jb	.L_g_zero_scalar
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %r10
	jmp	.L_g_zero_vector

.L_g_zero_scalar:
	testq	%r10, %r10
	jz	.L_g_zero_done
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%r10
	jmp	.L_g_zero_scalar

.L_g_zero_done:
	movq	-72(%rbp), %rdx		/* current F row */
	movq	%r13, %r11		/* nj iterations */

.L_g_k:
	vbroadcastsd (%rsi), %ymm1
	addq	$8, %rsi

	movq	%rdx, %rax
	movq	%rdi, %r9
	movq	%r15, %r10

.L_g_vector:
	cmpq	$4, %r10
	jb	.L_g_scalar
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r9), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9)
	addq	$32, %rax
	addq	$32, %r9
	subq	$4, %r10
	jmp	.L_g_vector

.L_g_scalar:
	testq	%r10, %r10
	jz	.L_g_k_done
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r9), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9)
	addq	$8, %rax
	addq	$8, %r9
	decq	%r10
	jmp	.L_g_scalar

.L_g_k_done:
	addq	%r8, %rdx
	decq	%r11
	jnz	.L_g_k

	addq	%r8, %rdi
	incq	%rcx
	cmpq	%r12, %rcx
	jb	.L_g_row

	vzeroupper
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
