	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Handle out-of-range sizes without accessing either matrix. */
	cmpq	$3, %rsi
	jl	.Lreturn
	testq	%rdi, %rdi
	jle	.Lreturn

	movq	%rdi, %r12		/* remaining time steps */
	movq	%rdx, %r8		/* current source: initially A */
	movq	%rcx, %r9		/* current destination: initially B */

	leaq	-2(%rsi), %rbx		/* m = n - 2 */
	movq	%rbx, %r14
	shrq	$2, %r14		/* vectors per row: m / 4 */
	movq	%rbx, %rbp
	andq	$3, %rbp		/* scalar tail: m % 4 */

	leaq	(,%rsi,8), %r15		/* s = 8*n, row stride in bytes */
	movq	%r15, %rcx
	negq	%rcx			/* -s, for the row above */

	vbroadcastsd	.LC0(%rip), %ymm5

.Ltime_loop:
	movq	$2, %r13		/* A -> B, then B -> A */

.Lpass_loop:
	movq	%rbx, %r11		/* m interior rows */
	leaq	8(%r8,%r15), %rsi	/* source element (1,1) */
	leaq	8(%r9,%r15), %rdi	/* destination element (1,1) */

.Lrow_loop:
	movq	%rsi, %rax
	movq	%rdi, %rdx
	movq	%r14, %r10
	testq	%r10, %r10
	jz	.Ltail_setup

.Lvector_loop:
	vmovupd	(%rax), %ymm0		/* centre */
	vmovupd	-8(%rax), %ymm1		/* left */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rax), %ymm1		/* right */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rax,%rcx), %ymm1	/* up */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rax,%r15), %ymm1	/* down */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	decq	%r10
	jnz	.Lvector_loop

.Ltail_setup:
	movq	%rbp, %r10
	testq	%r10, %r10
	jz	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rax), %xmm0		/* centre */
	vmovsd	-8(%rax), %xmm1		/* left */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%rax), %xmm1		/* right */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rax,%rcx), %xmm1	/* up */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rax,%r15), %xmm1	/* down */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%r10
	jnz	.Lscalar_loop

.Lrow_done:
	addq	%r15, %rsi
	addq	%r15, %rdi
	decq	%r11
	jnz	.Lrow_loop

	xchgq	%r8, %r9		/* exchange source and destination */
	decq	%r13
	jnz	.Lpass_loop

	decq	%r12
	jnz	.Ltime_loop

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
