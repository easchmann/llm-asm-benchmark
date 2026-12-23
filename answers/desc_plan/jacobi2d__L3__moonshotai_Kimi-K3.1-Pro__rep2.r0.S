	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r12		/* current source: initially A */
	movq	%rcx, %r13		/* current destination: initially B */
	movq	%rdi, %r14		/* remaining time steps */
	movq	%rsi, %r15
	subq	$2, %r15		/* m = n - 2 */
	movq	%rsi, %rbp
	salq	$3, %rbp		/* row stride = 8*n bytes */

	vbroadcastsd	.LC0(%rip), %ymm2

.Ltime_loop:
	movl	$2, %ebx		/* two sweeps per time step */

.Lsweep_init:
	movq	%r15, %r8		/* number of interior rows */
	leaq	8(%r12,%rbp), %rax	/* source element (1,1) */
	leaq	8(%r13,%rbp), %rdx	/* destination element (1,1) */

.Lrow_loop:
	xorl	%esi, %esi		/* byte offset from column 1 */
	movq	%r15, %rcx		/* remaining interior columns */

.Lvector_test:
	cmpq	$4, %rcx
	jb	.Lscalar_test

	leaq	(%rax,%rsi), %r9	/* source center address */

	vmovupd	(%r9), %ymm0		/* center */
	vmovupd	-8(%r9), %ymm1		/* left */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r9), %ymm1		/* right */
	vaddpd	%ymm1, %ymm0, %ymm0

	movq	%r9, %r10
	subq	%rbp, %r10
	vmovupd	(%r10), %ymm1		/* up */
	vaddpd	%ymm1, %ymm0, %ymm0

	leaq	(%r9,%rbp), %r10
	vmovupd	(%r10), %ymm1		/* down */
	vaddpd	%ymm1, %ymm0, %ymm0

	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rsi)

	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Lvector_test

.Lscalar_test:
	testq	%rcx, %rcx
	jz	.Lrow_done

.Lscalar_loop:
	leaq	(%rax,%rsi), %r9

	vmovsd	(%r9), %xmm0		/* center */
	vmovsd	-8(%r9), %xmm1		/* left */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r9), %xmm1		/* right */
	vaddsd	%xmm1, %xmm0, %xmm0

	movq	%r9, %r10
	subq	%rbp, %r10
	vmovsd	(%r10), %xmm1		/* up */
	vaddsd	%xmm1, %xmm0, %xmm0

	leaq	(%r9,%rbp), %r10
	vmovsd	(%r10), %xmm1		/* down */
	vaddsd	%xmm1, %xmm0, %xmm0

	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rsi)

	addq	$8, %rsi
	decq	%rcx
	jne	.Lscalar_loop

.Lrow_done:
	addq	%rbp, %rax
	addq	%rbp, %rdx
	decq	%r8
	jne	.Lrow_loop

	xchgq	%r12, %r13		/* swap source and destination */
	decq	%rbx
	jne	.Lsweep_init

	decq	%r14
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
