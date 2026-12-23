	.section .rodata
	.p2align 3
.LCquarter:
	.double 0.25
.LCeighth:
	.double 0.125

	.text
	.globl	heat3d
	.type	heat3d, @function

/*
 * Expand one complete source-to-destination stencil pass.
 *
 * RSI and RDI are the source and destination cursors.  RBX holds
 * m = n - 2, R14 holds the row stride in bytes, and R15 holds the
 * plane stride in bytes.
 */
	.macro	HEAT_PASS src, dst
	movq	\src, %r8
	movq	\dst, %r9

	/* Start both cursors at element (1,1,1): P + R + 8 bytes. */
	leaq	8(%r15,%r14,1), %rdx
	leaq	(%r8,%rdx), %rsi
	leaq	(%r9,%rdx), %rdi

	movq	%rbx, %r10
.Lheat_i\@:
	movq	%rbx, %r11
.Lheat_j\@:
	/* Number of four-double vector iterations in this row. */
	movq	%rbx, %rax
	shrq	$2, %rax
	testq	%rax, %rax
	jz	.Lheat_tail_setup\@

.Lheat_vector\@:
	vmovupd	(%rsi), %ymm0		/* center values */
	vmovupd	-8(%rsi), %ymm1		/* k - 1 */
	vmovupd	8(%rsi), %ymm2		/* k + 1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%rsi, %rdx
	subq	%r14, %rdx
	vmovupd	(%rdx), %ymm2		/* j - 1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%rsi, %rdx
	addq	%r14, %rdx
	vmovupd	(%rdx), %ymm2		/* j + 1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%rsi, %rdx
	subq	%r15, %rdx
	vmovupd	(%rdx), %ymm2		/* i - 1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	movq	%rsi, %rdx
	addq	%r15, %rdx
	vmovupd	(%rdx), %ymm2		/* i + 1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	/* C + 0.125*(S - 6*C) = 0.25*C + 0.125*S. */
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm14, %ymm0, %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)

	addq	$32, %rsi
	addq	$32, %rdi
	decq	%rax
	jnz	.Lheat_vector\@

.Lheat_tail_setup\@:
	movq	%rbx, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	.Lheat_row_done\@

.Lheat_scalar\@:
	vmovsd	(%rsi), %xmm0		/* center value */
	vmovsd	-8(%rsi), %xmm1		/* k - 1 */
	vmovsd	8(%rsi), %xmm2		/* k + 1 */
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%rsi, %rdx
	subq	%r14, %rdx
	vmovsd	(%rdx), %xmm2		/* j - 1 */
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%rsi, %rdx
	addq	%r14, %rdx
	vmovsd	(%rdx), %xmm2		/* j + 1 */
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%rsi, %rdx
	subq	%r15, %rdx
	vmovsd	(%rdx), %xmm2		/* i - 1 */
	vaddsd	%xmm2, %xmm1, %xmm1

	movq	%rsi, %rdx
	addq	%r15, %rdx
	vmovsd	(%rdx), %xmm2		/* i + 1 */
	vaddsd	%xmm2, %xmm1, %xmm1

	vmulsd	%xmm15, %xmm1, %xmm1
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)

	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rax
	jnz	.Lheat_scalar\@

.Lheat_row_done\@:
	/* Skip the final k boundary and the next row's initial boundary. */
	addq	$16, %rsi
	addq	$16, %rdi
	decq	%r11
	jnz	.Lheat_j\@

	/* Advance from (i,n-1,1) to (i+1,1,1). */
	leaq	(%rsi,%r14,2), %rsi
	leaq	(%rdi,%r14,2), %rdi
	decq	%r10
	jnz	.Lheat_i\@
	.endm

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		/* remaining time steps */
	movq	%rdx, %r12		/* A */
	movq	%rcx, %r13		/* B */

	movq	%rsi, %rbx
	subq	$2, %rbx		/* m = n - 2 */

	leaq	0(,%rsi,8), %r14	/* R = 8*n */
	movq	%rsi, %rax
	imulq	%rsi, %rax
	leaq	0(,%rax,8), %r15	/* P = 8*n*n */

	vbroadcastsd	.LCquarter(%rip), %ymm14
	vbroadcastsd	.LCeighth(%rip), %ymm15

.Lheat_time_loop:
	HEAT_PASS	%r12, %r13	/* A -> B */
	HEAT_PASS	%r13, %r12	/* B -> A */

	decq	%rbp
	jnz	.Lheat_time_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
