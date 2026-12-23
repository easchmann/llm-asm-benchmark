/* mm2: computes tmp = alpha * A * B, then D = beta * D + tmp * C */
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp			/* local: stores D pointer */

	/* Save arguments */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8, %rbx		/* tmp */
	movq	%r9, %r10		/* A */

	/* Load stack arguments */
	movq	16(%rbp), %r11		/* B */
	movq	24(%rbp), %r9		/* C */
	movq	32(%rbp), %r8		/* D */
	movq	%r8, -8(%rbp)		/* save D for later */

	/* Save alpha and beta in non‑volatile xmm regs */
	vmovapd	%xmm0, %xmm8		/* alpha */
	vmovapd	%xmm1, %xmm9		/* beta */

	/* ==================== Phase 1: tmp = alpha * A * B ==================== */
	xorq	%rsi, %rsi		/* i = 0 */
.L1_i_loop:
	cmpq	%r12, %rsi
	jge	.L1_i_done

	/* tmp_row = tmp + i*nj */
	movq	%rsi, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rcx	/* rcx = tmp_row */

	/* A_row = A + i*nk */
	movq	%rsi, %rax
	imulq	%r14, %rax
	shlq	$3, %rax
	leaq	(%r10, %rax), %rdx	/* rdx = A_row */

	xorq	%rdi, %rdi		/* j = 0 */
.L1_j_loop:
	cmpq	%r13, %rdi
	jge	.L1_j_done

	/* tmp_row[j] = 0.0 */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx, %rdi, 8)

	/* k = 0 */
	xorq	%r8, %r8
.L1_k_loop:
	cmpq	%r14, %r8
	jge	.L1_k_done

	/* xmm0 = alpha * A_row[k] */
	vmovsd	(%rdx, %r8, 8), %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0

	/* B[k*nj + j] address = B_base + (k*nj + j)*8 */
	movq	%r8, %rax
	imulq	%r13, %rax
	addq	%rdi, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	vmovsd	(%rax), %xmm1

	/* xmm0 = alpha * A * B */
	vmulsd	%xmm1, %xmm0, %xmm0

	/* tmp_row[j] += xmm0 */
	vmovsd	(%rcx, %rdi, 8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0
	vmovsd	%xmm0, (%rcx, %rdi, 8)

	incq	%r8
	jmp	.L1_k_loop
.L1_k_done:

	incq	%rdi
	jmp	.L1_j_loop
.L1_j_done:

	incq	%rsi
	jmp	.L1_i_loop
.L1_i_done:

	/* ==================== Phase 2: D = beta*D + tmp * C ==================== */
	xorq	%rsi, %rsi		/* i = 0 */
.L2_i_loop:
	cmpq	%r12, %rsi
	jge	.L2_i_done

	/* tmp_row = tmp + i*nj */
	movq	%rsi, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rcx	/* rcx = tmp_row */

	xorq	%rdi, %rdi		/* j = 0 */
.L2_j_loop:
	cmpq	%r15, %rdi
	jge	.L2_j_done

	/* Compute D_addr = D + (i*nl + j)*8 */
	movq	-8(%rbp), %rdx
	movq	%rsi, %rax
	imulq	%r15, %rax
	addq	%rdi, %rax
	shlq	$3, %rax
	addq	%rdx, %rax
	movq	%rax, %rdx		/* rdx = D_addr */

	/* Load D and multiply by beta */
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0

	/* k loop */
	xorq	%r8, %r8
.L2_k_loop:
	cmpq	%r13, %r8
	jge	.L2_k_done

	/* tmp_val = tmp_row[k] */
	vmovsd	(%rcx, %r8, 8), %xmm1

	/* C[k*nl + j] address = C + (k*nl + j)*8 */
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%rdi, %rax
	shlq	$3, %rax
	addq	%r9, %rax
	vmovsd	(%rax), %xmm2

	/* Accumulate */
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%r8
	jmp	.L2_k_loop
.L2_k_done:

	/* Store result back to D */
	vmovsd	%xmm0, (%rdx)

	incq	%rdi
	jmp	.L2_j_loop
.L2_j_done:

	incq	%rsi
	jmp	.L2_i_loop
.L2_i_done:

	/* Epilogue */
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
