	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* remaining time steps */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* source: initially A */
	movq	%rcx, %r15		/* destination: initially B */

	leaq	-1(%r13), %rsi		/* rows satisfy i < n-1 */
	movq	%r13, %r11
	salq	$3, %r11		/* row size in bytes */
	vbroadcastsd	.LC0(%rip), %ymm7	/* 0.2 in every lane */

.Ltime_loop:
	movq	$2, %rdi		/* two phases per time step */

.Lphase_loop:
	movq	$1, %rbx		/* i = 1 */

.Lrow_loop:
	cmpq	%rsi, %rbx
	jge	.Lrows_done

	movq	%rbx, %rax
	imulq	%r13, %rax		/* i*n */

	/* Start all pointers at column 1. */
	leaq	8(%r15,%rax,8), %r8	/* &destination[i][1] */
	leaq	8(%r14,%rax,8), %r9	/* &source[i][1] */
	leaq	(%r9,%r11,1), %r10	/* &source[i+1][1] */
	movq	%r9, %rdx
	subq	%r11, %rdx		/* &source[i-1][1] */

	movq	%r13, %rcx
	subq	$2, %rcx		/* n-2 interior columns remain */

	/* Compute four adjacent columns at a time. */
.Lvector_loop:
	cmpq	$4, %rcx
	jl	.Lscalar_loop

	vmovupd	(%r9), %ymm0
	vaddpd	-8(%r9), %ymm0, %ymm0
	vaddpd	8(%r9), %ymm0, %ymm0
	vaddpd	(%r10), %ymm0, %ymm0
	vaddpd	(%rdx), %ymm0, %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)

	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %r10
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lvector_loop

	/* Handle the remaining zero to three columns. */
.Lscalar_loop:
	testq	%rcx, %rcx
	je	.Lrow_done

	vmovsd	(%r9), %xmm0
	vaddsd	-8(%r9), %xmm0, %xmm0
	vaddsd	8(%r9), %xmm0, %xmm0
	vaddsd	(%r10), %xmm0, %xmm0
	vaddsd	(%rdx), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %rdx
	decq	%rcx
	jmp	.Lscalar_loop

.Lrow_done:
	incq	%rbx
	jmp	.Lrow_loop

.Lrows_done:
	/* First swap selects B -> A; the second restores A -> B. */
	xchgq	%r14, %r15
	decq	%rdi
	jnz	.Lphase_loop

	decq	%r12
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
