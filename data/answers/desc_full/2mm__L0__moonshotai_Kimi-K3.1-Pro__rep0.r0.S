	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save dimensions and row strides in callee-saved registers. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	leaq	(, %r13, 8), %rbx	/* nj * 8 */
	leaq	(, %r15, 8), %rbp	/* nl * 8 */

	movq	56(%rsp), %r10		/* B */
	movq	%r8, %r11		/* current tmp row */
	movq	%r12, %rdi		/* outer-loop counter */

	vmovapd	%xmm0, %xmm14		/* preserve alpha */
	vmovapd	%xmm1, %xmm15		/* preserve beta */

	/*
	 * First product.  Iterate over k outside j so both tmp and B are
	 * accessed contiguously.  Each tmp element still receives its terms
	 * in increasing k order.
	 */
.Ltmp_row_loop:
	/* Zero the current tmp row. */
	xorl	%eax, %eax		/* byte offset within row */
	movq	%r13, %rcx
	vxorpd	%ymm1, %ymm1, %ymm1

.Ltmp_zero_vector:
	cmpq	$4, %rcx
	jb	.Ltmp_zero_tail
	vmovupd	%ymm1, (%r11, %rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Ltmp_zero_vector

.Ltmp_zero_tail:
	testq	%rcx, %rcx
	je	.Ltmp_zero_done
.Ltmp_zero_scalar:
	vmovsd	%xmm1, (%r11, %rax)
	addq	$8, %rax
	decq	%rcx
	jne	.Ltmp_zero_scalar

.Ltmp_zero_done:
	movq	%r14, %rdx		/* nk */
	movq	%r10, %rsi		/* current B row */

.Ltmp_k_loop:
	/* ymm0/xmm0 = alpha * A[i,k], broadcast for vector updates. */
	vmulsd	(%r9), %xmm14, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	xorl	%eax, %eax
	movq	%r13, %rcx

.Ltmp_j_vector:
	cmpq	$4, %rcx
	jb	.Ltmp_j_tail
	vmovupd	(%r11, %rax), %ymm1
	vmulpd	(%rsi, %rax), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r11, %rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Ltmp_j_vector

.Ltmp_j_tail:
	testq	%rcx, %rcx
	je	.Ltmp_k_done
.Ltmp_j_scalar:
	vmovsd	(%r11, %rax), %xmm1
	vmulsd	(%rsi, %rax), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r11, %rax)
	addq	$8, %rax
	decq	%rcx
	jne	.Ltmp_j_scalar

.Ltmp_k_done:
	addq	$8, %r9			/* next A element */
	addq	%rbx, %rsi		/* next B row */
	decq	%rdx
	jne	.Ltmp_k_loop

	addq	%rbx, %r11		/* next tmp row */
	decq	%rdi
	jne	.Ltmp_row_loop

	/* Second product: D = beta*D + tmp*C. */
	movq	64(%rsp), %r11		/* C base */
	movq	72(%rsp), %rdi		/* current D row */
	movq	%r12, %rsi		/* ni */
	vbroadcastsd	%xmm15, %ymm15	/* beta */

.Ld_row_loop:
	/* Scale the current D row by beta. */
	xorl	%eax, %eax
	movq	%r15, %rcx

.Ld_scale_vector:
	cmpq	$4, %rcx
	jb	.Ld_scale_tail
	vmulpd	(%rdi, %rax), %ymm15, %ymm1
	vmovupd	%ymm1, (%rdi, %rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Ld_scale_vector

.Ld_scale_tail:
	testq	%rcx, %rcx
	je	.Ld_scale_done
.Ld_scale_scalar:
	vmulsd	(%rdi, %rax), %xmm15, %xmm1
	vmovsd	%xmm1, (%rdi, %rax)
	addq	$8, %rax
	decq	%rcx
	jne	.Ld_scale_scalar

.Ld_scale_done:
	movq	%r13, %rdx		/* nj terms */
	movq	%r8, %r10		/* current tmp element */
	movq	%r11, %r9		/* current C row */

.Ld_k_loop:
	vbroadcastsd	(%r10), %ymm0
	xorl	%eax, %eax
	movq	%r15, %rcx

.Ld_j_vector:
	cmpq	$4, %rcx
	jb	.Ld_j_tail
	vmovupd	(%rdi, %rax), %ymm1
	vmulpd	(%r9, %rax), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi, %rax)
	addq	$32, %rax
	subq	$4, %rcx
	jmp	.Ld_j_vector

.Ld_j_tail:
	testq	%rcx, %rcx
	je	.Ld_k_done
.Ld_j_scalar:
	vmovsd	(%rdi, %rax), %xmm1
	vmulsd	(%r9, %rax), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi, %rax)
	addq	$8, %rax
	decq	%rcx
	jne	.Ld_j_scalar

.Ld_k_done:
	addq	$8, %r10		/* next tmp element */
	addq	%rbp, %r9		/* next C row */
	decq	%rdx
	jne	.Ld_k_loop

	addq	%rbx, %r8		/* next tmp row */
	addq	%rbp, %rdi		/* next D row */
	decq	%rsi
	jne	.Ld_row_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
