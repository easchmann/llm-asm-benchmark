	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	/* Arguments:
	   rdi = tsteps, rsi = n, rdx = A, rcx = B */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r12		/* r12 = source array */
	movq	%rcx, %r13		/* r13 = destination array */

	movq	%rsi, %r14
	salq	$3, %r14		/* r14 = row stride in bytes */
	movq	%r14, %rdx
	negq	%rdx			/* rdx = negative row stride */

	leaq	-2(%rsi), %r15		/* number of interior rows/columns */
	vbroadcastsd	.LC0(%rip), %ymm0	/* 0.2 in all four lanes */

.Ltstep_loop:
	movl	$2, %ebx		/* B <- A, then A <- B */

.Lpass_loop:
	movq	%r15, %r11		/* interior row counter */
	leaq	(%r12,%r14), %rbp	/* source row 1 */
	leaq	(%r13,%r14), %r10	/* destination row 1 */

.Lrow_loop:
	leaq	8(%rbp), %r8		/* source (i,1) */
	leaq	8(%r10), %r9		/* destination (i,1) */

	movq	%r15, %rcx
	shrq	$2, %rcx		/* four columns per iteration */
	testq	%rcx, %rcx
	jz	.Lscalar_setup

.Lvector_loop:
	/* Keep the same addition order as the scalar expression:
	   center + left + right + below + above. */
	vmovupd	(%r8), %ymm1
	vaddpd	-8(%r8), %ymm1, %ymm1
	vaddpd	8(%r8), %ymm1, %ymm1
	vaddpd	(%r8,%r14), %ymm1, %ymm1
	vaddpd	(%r8,%rdx), %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	decq	%rcx
	jnz	.Lvector_loop

.Lscalar_setup:
	movq	%r15, %rcx
	andl	$3, %ecx		/* remaining 0--3 columns */
	jz	.Lrow_done

.Lscalar_loop:
	vmovsd	(%r8), %xmm1
	vaddsd	-8(%r8), %xmm1, %xmm1
	vaddsd	8(%r8), %xmm1, %xmm1
	vaddsd	(%r8,%r14), %xmm1, %xmm1
	vaddsd	(%r8,%rdx), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9)

	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jnz	.Lscalar_loop

.Lrow_done:
	addq	%r14, %rbp
	addq	%r14, %r10
	decq	%r11
	jnz	.Lrow_loop

	/* The next pass reads the array just written. */
	xchgq	%r12, %r13
	decl	%ebx
	jnz	.Lpass_loop

	decq	%rdi
	jnz	.Ltstep_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
