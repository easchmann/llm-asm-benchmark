	.text
	.globl	mm3
	.type	mm3, @function
	.p2align	4
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the sizes in callee-saved registers. */
	movq	%r8, %rbx		/* nm */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	/* r9 remains the base address of E. */

	/*
	 * Phase 1: E = A B.
	 * r8  = current A row
	 * r10 = current B reduction row
	 * r11 = current E row
	 */
	movq	16(%rbp), %r8
	movq	%r9, %r11
	xorl	%edi, %edi		/* i = 0 */

.Lp1_row:
	movq	24(%rbp), %r10		/* B row 0 */
	vbroadcastsd	(%r8), %ymm0	/* A(i,0) */
	movq	%r11, %rcx
	movq	%r10, %rdx
	movq	%r13, %rax		/* nj columns */

.Lp1_init_vector:
	cmpq	$4, %rax
	jb	.Lp1_init_tail
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lp1_init_vector

.Lp1_init_tail:
	testq	%rax, %rax
	jz	.Lp1_init_done
.Lp1_init_scalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jne	.Lp1_init_scalar

.Lp1_init_done:
	movq	$1, %rsi		/* k = 1 */
	cmpq	%r14, %rsi
	jae	.Lp1_row_done

.Lp1_reduce:
	movq	%r13, %rax
	shlq	$3, %rax
	addq	%rax, %r10		/* advance to B row k */
	vbroadcastsd	(%r8,%rsi,8), %ymm0
	movq	%r11, %rcx
	movq	%r10, %rdx
	movq	%r13, %rax

.Lp1_update_vector:
	cmpq	$4, %rax
	jb	.Lp1_update_tail
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rcx), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lp1_update_vector

.Lp1_update_tail:
	testq	%rax, %rax
	jz	.Lp1_update_done
.Lp1_update_scalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rcx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jne	.Lp1_update_scalar

.Lp1_update_done:
	incq	%rsi
	cmpq	%r14, %rsi
	jb	.Lp1_reduce

.Lp1_row_done:
	movq	%r14, %rax
	shlq	$3, %rax
	addq	%rax, %r8		/* next A row: 8*nk bytes */
	movq	%r13, %rax
	shlq	$3, %rax
	addq	%rax, %r11		/* next E row: 8*nj bytes */
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lp1_row

	/*
	 * Phase 2: F = C D.
	 * r8  = current C row
	 * r10 = current D reduction row
	 * r11 = current F row
	 */
	movq	40(%rbp), %r8
	movq	32(%rbp), %r11
	xorl	%edi, %edi		/* j = 0 */

.Lp2_row:
	movq	48(%rbp), %r10		/* D row 0 */
	vbroadcastsd	(%r8), %ymm0	/* C(j,0) */
	movq	%r11, %rcx
	movq	%r10, %rdx
	movq	%r15, %rax		/* nl columns */

.Lp2_init_vector:
	cmpq	$4, %rax
	jb	.Lp2_init_tail
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lp2_init_vector

.Lp2_init_tail:
	testq	%rax, %rax
	jz	.Lp2_init_done
.Lp2_init_scalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jne	.Lp2_init_scalar

.Lp2_init_done:
	movq	$1, %rsi		/* m = 1 */
	cmpq	%rbx, %rsi
	jae	.Lp2_row_done

.Lp2_reduce:
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r10		/* advance to D row m */
	vbroadcastsd	(%r8,%rsi,8), %ymm0
	movq	%r11, %rcx
	movq	%r10, %rdx
	movq	%r15, %rax

.Lp2_update_vector:
	cmpq	$4, %rax
	jb	.Lp2_update_tail
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rcx), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lp2_update_vector

.Lp2_update_tail:
	testq	%rax, %rax
	jz	.Lp2_update_done
.Lp2_update_scalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rcx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jne	.Lp2_update_scalar

.Lp2_update_done:
	incq	%rsi
	cmpq	%rbx, %rsi
	jb	.Lp2_reduce

.Lp2_row_done:
	movq	%rbx, %rax
	shlq	$3, %rax
	addq	%rax, %r8		/* next C row: 8*nm bytes */
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r11		/* next F row: 8*nl bytes */
	incq	%rdi
	cmpq	%r13, %rdi
	jb	.Lp2_row

	/*
	 * Phase 3: G = E F.
	 * r8  = current E row
	 * r10 = current F reduction row
	 * r11 = current G row
	 */
	movq	%r9, %r8
	movq	56(%rbp), %r11
	xorl	%edi, %edi		/* i = 0 */

.Lp3_row:
	movq	32(%rbp), %r10		/* F row 0 */
	vbroadcastsd	(%r8), %ymm0	/* E(i,0) */
	movq	%r11, %rcx
	movq	%r10, %rdx
	movq	%r15, %rax		/* nl columns */

.Lp3_init_vector:
	cmpq	$4, %rax
	jb	.Lp3_init_tail
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lp3_init_vector

.Lp3_init_tail:
	testq	%rax, %rax
	jz	.Lp3_init_done
.Lp3_init_scalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jne	.Lp3_init_scalar

.Lp3_init_done:
	movq	$1, %rsi		/* j = 1 */
	cmpq	%r13, %rsi
	jae	.Lp3_row_done

.Lp3_reduce:
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r10		/* advance to F row j */
	vbroadcastsd	(%r8,%rsi,8), %ymm0
	movq	%r11, %rcx
	movq	%r10, %rdx
	movq	%r15, %rax

.Lp3_update_vector:
	cmpq	$4, %rax
	jb	.Lp3_update_tail
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rcx), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx)
	addq	$32, %rdx
	addq	$32, %rcx
	subq	$4, %rax
	jmp	.Lp3_update_vector

.Lp3_update_tail:
	testq	%rax, %rax
	jz	.Lp3_update_done
.Lp3_update_scalar:
	vmovsd	(%rdx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rcx), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jne	.Lp3_update_scalar

.Lp3_update_done:
	incq	%rsi
	cmpq	%r13, %rsi
	jb	.Lp3_reduce

.Lp3_row_done:
	movq	%r13, %rax
	shlq	$3, %rax
	addq	%rax, %r8		/* next E row: 8*nj bytes */
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r11		/* next G row: 8*nl bytes */
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lp3_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
