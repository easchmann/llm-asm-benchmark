	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		/* remaining time steps */
	movq	%rsi, %rbx		/* n */
	movq	%rdx, %r12		/* source array, initially A */
	movq	%rcx, %r13		/* destination array, initially B */

	/* r8/r9: positive/negative byte stride in the i direction. */
	movq	%rbx, %rax
	imulq	%rbx, %rax
	shlq	$3, %rax
	movq	%rax, %r8
	movq	%rax, %r9
	negq	%r9

	/* r10/r11: positive/negative byte stride in the j direction. */
	movq	%rbx, %r10
	shlq	$3, %r10
	movq	%r10, %r11
	negq	%r11

	vbroadcastsd	.LC_eighth(%rip), %ymm14
	vbroadcastsd	.LC_quarter(%rip), %ymm15

.Ltime_loop:
	movl	$2, %r14d		/* A -> B, then B -> A */

.Lpass_loop:
	/* Point to (i,j,k) = (1,1,1). */
	leaq	8(%r12,%r8), %rsi
	addq	%r10, %rsi
	leaq	8(%r13,%r8), %rdi
	addq	%r10, %rdi

	movq	%rbx, %rbp
	subq	$2, %rbp		/* number of interior i planes */

.Li_loop:
	movq	%rbx, %rcx
	subq	$2, %rcx		/* number of interior j rows */

.Lj_loop:
	movq	%rbx, %rax
	subq	$2, %rax		/* number of interior k elements */

	cmpq	$4, %rax
	jb	.Lscalar_test

	/* Four consecutive k elements at a time. */
.Lvector_loop:
	vmovupd	(%rsi), %ymm0			/* center */

	vmovupd	(%rsi,%r8), %ymm1		/* i + 1 */
	vmovupd	(%rsi,%r9), %ymm2		/* i - 1 */
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	(%rsi,%r10), %ymm2		/* j + 1 */
	vmovupd	(%rsi,%r11), %ymm3		/* j - 1 */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	vmovupd	8(%rsi), %ymm2			/* k + 1 */
	vmovupd	-8(%rsi), %ymm3			/* k - 1 */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	/* 0.25 * center + 0.125 * sum of the six neighbors. */
	vmulpd	%ymm14, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm0, %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)

	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lvector_loop

.Lscalar_test:
	testq	%rax, %rax
	jz	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rsi), %xmm0		/* center */

	vmovsd	(%rsi,%r8), %xmm1
	vaddsd	(%rsi,%r9), %xmm1, %xmm1

	vmovsd	(%rsi,%r10), %xmm2
	vaddsd	(%rsi,%r11), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	8(%rsi), %xmm2
	vaddsd	-8(%rsi), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmulsd	%xmm14, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)

	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rax
	jnz	.Lscalar_loop

.Lrow_done:
	/* Skip the two k boundary elements to reach the next j row. */
	addq	$16, %rsi
	addq	$16, %rdi
	decq	%rcx
	jnz	.Lj_loop

	/* Skip the two remaining j rows to reach the next i plane. */
	leaq	(%rsi,%r10,2), %rsi
	leaq	(%rdi,%r10,2), %rdi
	decq	%rbp
	jnz	.Li_loop

	/* Exchange source and destination for the second half-step. */
	xchgq	%r12, %r13
	decq	%r14
	jnz	.Lpass_loop

	decq	%r15
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	3
.LC_eighth:
	.double	0.125
.LC_quarter:
	.double	0.25

	.section	.note.GNU-stack,"",@progbits
