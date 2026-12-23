	.text
	.globl	mm3
	.p2align	4, 0x90
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Total stack frame for spills + 7 extra args + alignment */
	subq	$104, %rsp

	/* Store all arguments into safe, known locations */
	movq	%rdx,  0(%rsp)		/* nk */
	movq	%rcx,  8(%rsp)		/* nl */
	movq	%r8,  16(%rsp)		/* nm */
	movq	%r9,  24(%rsp)		/* E */

	/* Stack args start at rsp+104+48+8 = rsp+160 */
	movq	160(%rsp), %rax
	movq	%rax,  32(%rsp)		/* A */
	movq	168(%rsp), %rax
	movq	%rax,  40(%rsp)		/* B */
	movq	176(%rsp), %rax
	movq	%rax,  48(%rsp)		/* F */
	movq	184(%rsp), %rax
	movq	%rax,  56(%rsp)		/* C */
	movq	192(%rsp), %rax
	movq	%rax,  64(%rsp)		/* D */
	movq	200(%rsp), %rax
	movq	%rax,  72(%rsp)		/* G */

	/* Also store ni, nj */
	movq	%rdi, 80(%rsp)		/* ni */
	movq	%rsi, 88(%rsp)		/* nj */

	/* We now have 8 bytes slack at 96-103. All good. */

	/* ===================================== */
	/*         Phase 1: E = A * B            */
	/* ===================================== */
	/* E: ni x nj (row-major, stride nj)     */
	/* A: ni x nk (row-major, stride nk)     */
	/* B: nk x nj (row-major, stride nj)     */

	movq	80(%rsp), %r12		/* ni */
	movq	88(%rsp), %r13		/* nj */
	movq	 0(%rsp), %r14		/* nk */

	xorq	%r15, %r15		/* i */
.L1_i:
	cmpq	%r12, %r15
	jge	.L1_done

	movq	32(%rsp), %rax		/* A row ptr = A + i*nk*8 */
	addq	%r14, %rax		/* (advance AFTER first use; see below) */
	/* Actually compute properly: */
	movq	32(%rsp), %rax
	imulq	%r14, %r15		/* i * nk */
	leaq	(%rax, %r15, 8), %rbx	/* rbx = A row ptr */

	movq	24(%rsp), %rdi		/* E row ptr = E + i*nj*8 */
	movq	88(%rsp), %rax
	imulq	%rax, %r15		/* r15 = i*nj (reused) */
	/* r15 now holds i*nj; restore i from counter below. */

	/* Let's just recompute i from scratch more simply. */
	/* Actually, let's use an explicit counter. */
	/* Too messy. Rewrite phase 1 cleanly below. */

	jmp	.L1_restart

.L1_done:
	jmp	.L2_start

.L1_restart:

/* ---- Clean Phase 1 ---- */
	xorq	%r15, %r15		/* i counter */
.L1i:
	cmpq	%r12, %r15
	jge	.L1done

	/* rbx = A + i*nk*8 */
	movq	%r15, %rax
	imulq	%r14, %rax
	movq	32(%rsp), %rbx
	leaq	(%rbx, %rax, 8), %rbx

	/* rsi = E + i*nj*8 */
	movq	%r15, %rax
	imulq	%r13, %rax
	movq	24(%rsp), %rsi
	leaq	(%rsi, %rax, 8), %rsi

	xorq	%rcx, %rcx		/* j counter */
.L1j:
	cmpq	%r13, %rcx
	jge	.L1jdone

	/* Compute G[i][j] = sum_k A[i][k] * B[k][j] */

	/* Check if 4 columns fit */
	movq	%r13, %rax
	subq	%rcx, %rax		/* remaining columns */
	cmpq	$4, %rax
	jb	.L1scalar

	vpxor	%xmm0, %xmm0, %xmm0
	vpxor	%xmm1, %xmm1, %xmm1
	vpxor	%xmm2, %xmm2, %xmm2
	vpxor	%xmm3, %xmm3, %xmm3

	xorq	%r8, %r8		/* k counter */
	movq	%rbx, %r9		/* A row ptr */
	movq	40(%rsp), %r10		/* B base */
	/* B[k][j..j+3] at B + (k*nj + j)*8 */
.L1k4:
	cmpq	%r14, %r8
	jge	.L1k4done

	/* rdx = B + k*nj*8 */
	movq	%r8, %rdx
	imulq	%r13, %rdx
	leaq	(%r10, %rdx, 8), %rdx
	/* add j*8 */
	leaq	(%rdx, %rcx, 8), %rdx

	vbroadcastsd	(%r9), %ymm4
	vfmadd231pd	0(%rdx), %ymm4, %ymm0
	incq	%r8
	addq	$8, %r9
	jmp	.L1k4
.L1k4done:
	vmovupd	%ymm0, (%rsi, %rcx, 8)
	addq	$4, %rcx
	jmp	.L1j

.L1scalar:
	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r8, %r8		/* k */
	movq	%rbx, %r9		/* A row ptr */
.L1k1:
	cmpq	%r14, %r8
	jge	.L1k1done
	/* B[k][j] at B + k*nj*8 + j*8 */
	movq	%r8, %rdx
	imulq	%r13, %rdx
	movq	40(%rsp), %r10
	leaq	(%r10, %rdx, 8), %rdx
	leaq	(%rdx, %rcx, 8), %rdx

	vmovsd	(%r9), %xmm1
	vfmadd231sd	(%rdx), %xmm1, %xmm0
	incq	%r8
	addq	$8, %r9
	jmp	.L1k1
.L1k1done:
	vmovsd	%xmm0, (%rsi, %rcx, 8)
	incq	%rcx
	jmp	.L1j

.L1jdone:
	incq	%r15
	jmp	.L1i

.L1done:

.L2_start:
	/* ===================================== */
	/*         Phase 2: F = C * D            */
	/* ===================================== */
	/* F: nj x nl (row-major, stride nl)     */
	/* C: nj x nm (row-major, stride nm)     */
	/* D: nm x nl (row-major, stride nl)     */

	movq	88(%rsp), %r12		/* nj */
	movq	 8(%rsp), %r13		/* nl */
	movq	16(%rsp), %r14		/* nm */
	movq	56(%rsp), %r15		/* C base */
	movq	64(%rsp), %r11		/* D base */
	movq	48(%rsp), %rax		/* F base */

	xorq	%rdi, %rdi		/* i (0..nj-1) */
.L2i:
	cmpq	%r12, %rdi
	jge	.L2done

	/* C row ptr = C + i*nm*8 */
	movq	%rdi, %rbx
	imulq	%r14, %rbx
	leaq	(%r15, %rbx, 8), %rbx

	/* F row ptr = F + i*nl*8 */
	movq	%rdi, %rsi
	imulq	%r13, %rsi
	addq	%rax, %rsi

	xorq	%rcx, %rcx		/* j */
.L2j:
	cmpq	%r13, %rcx
	jge	.L2jdone

	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r8, %r8		/* k */
	movq	%rbx, %r9		/* C row ptr */
.L2k:
	cmpq	%r14, %r8
	jge	.L2kdone
	/* D[k][j] at D + k*nl*8 + j*8 */
	movq	%r8, %rdx
	imulq	%r13, %rdx
	leaq	(%r11, %rdx, 8), %rdx
	leaq	(%rdx, %rcx, 8), %rdx

	vmovsd	(%r9), %xmm1
	vfmadd231sd	(%rdx), %xmm1, %xmm0
	incq	%r8
	addq	$8, %r9
	jmp	.L2k
.L2kdone:
	vmovsd	%xmm0, (%rsi, %rcx, 8)
	incq	%rcx
	jmp	.L2j

.L2jdone:
	incq	%rdi
	jmp	.L2i

.L2done:

	/* ===================================== */
	/*         Phase 3: G = E * F            */
	/* ===================================== */
	/* G: ni x nl (row-major, stride nl)     */
	/* E: ni x nj (row-major, stride nj)     */
	/* F: nj x nl (row-major, stride nl)     */

	movq	80(%rsp), %r12		/* ni */
	movq	88(%rsp), %r13		/* nj */
	movq	 8(%rsp), %r14		/* nl */
	movq	24(%rsp), %r15		/* E base */
	movq	48(%rsp), %r11		/* F base */
	movq	72(%rsp), %rax		/* G base */

	xorq	%rdi, %rdi		/* i */
.L3i:
	cmpq	%r12, %rdi
	jge	.L3done

	/* E row ptr = E + i*nj*8 */
	movq	%rdi, %rbx
	imulq	%r13, %rbx
	leaq	(%r15, %rbx, 8), %rbx

	/* G row ptr = G + i*nl*8 */
	movq	%rdi, %rsi
	imulq	%r14, %rsi
	addq	%rax, %rsi

	xorq	%rcx, %rcx		/* j */
.L3j:
	cmpq	%r14, %rcx
	jge	.L3jdone

	vpxor	%xmm0, %xmm0, %xmm0
	xorq	%r8, %r8		/* k */
	movq	%rbx, %r9		/* E row ptr */
.L3k:
	cmpq	%r13, %r8
	jge	.L3kdone
	/* F[k][j] at F + k*nl*8 + j*8 */
	movq	%r8, %rdx
	imulq	%r14, %rdx
	leaq	(%r11, %rdx, 8), %rdx
	leaq	(%rdx, %rcx, 8), %rdx

	vmovsd	(%r9), %xmm1
	vfmadd231sd	(%rdx), %xmm1, %xmm0
	incq	%r8
	addq	$8, %r9
	jmp	.L3k
.L3kdone:
	vmovsd	%xmm0, (%rsi, %rcx, 8)
	incq	%rcx
	jmp	.L3j

.L3jdone:
	incq	%rdi
	jmp	.L3i

.L3done:

	vzeroupper
	addq	$104, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
