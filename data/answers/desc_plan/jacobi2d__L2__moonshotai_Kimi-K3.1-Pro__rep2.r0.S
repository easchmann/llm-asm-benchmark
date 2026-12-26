	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* remaining time steps */
	movq	%rdx, %r12		/* original A base */
	movq	%rcx, %r13		/* original B base */
	movq	%rsi, %r14		/* n */

	movq	%rsi, %r15
	shlq	$3, %r15		/* S = 8*n */
	movq	%r15, %rbp
	negq	%rbp			/* -S */

	vbroadcastsd	.LC0(%rip), %ymm5

.Ltime_loop:
	movq	%r12, %r8		/* first sweep: source A */
	movq	%r13, %r9		/* first sweep: destination B */
	movl	$2, %esi		/* two sweeps per time step */

.Lsweep:
	/* Start at element (1,1) in source and destination. */
	leaq	8(%r8,%r15), %r10
	leaq	8(%r9,%r15), %r11

	movq	%r14, %rcx
	subq	$2, %rcx		/* n-2 interior rows */

.Lrow_loop:
	movq	%r10, %rax		/* p = source (i,1) */
	movq	%r11, %rdx		/* q = destination (i,1) */

	movq	%r14, %rdi
	subq	$2, %rdi		/* n-2 interior columns */

	cmpq	$4, %rdi
	jb	.Lscalar_entry

.Lvector_loop:
	vmovupd	(%rax), %ymm0		/* center */
	vmovupd	-8(%rax), %ymm1		/* west */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rax), %ymm1		/* east */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rax,%r15), %ymm1	/* south */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%rax,%rbp), %ymm1	/* north */
	vaddpd	%ymm1, %ymm0, %ymm0

	vmulpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lvector_loop

.Lscalar_entry:
	testq	%rdi, %rdi
	je	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rax), %xmm0		/* center */
	vaddsd	-8(%rax), %xmm0, %xmm0	/* west */
	vaddsd	8(%rax), %xmm0, %xmm0	/* east */
	vaddsd	(%rax,%r15), %xmm0, %xmm0 /* south */
	vaddsd	(%rax,%rbp), %xmm0, %xmm0 /* north */
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%rdi
	jne	.Lscalar_loop

.Lrow_done:
	addq	%r15, %r10
	addq	%r15, %r11
	decq	%rcx
	jne	.Lrow_loop

	decq	%rsi
	je	.Ltime_step_done

	/* Second sweep: source B, destination A. */
	xchgq	%r8, %r9
	jmp	.Lsweep

.Ltime_step_done:
	decq	%rbx
	jne	.Ltime_loop

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
