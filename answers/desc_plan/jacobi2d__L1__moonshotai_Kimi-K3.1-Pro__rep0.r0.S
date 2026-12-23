	.section .rodata
	.p2align 3
.LC_point_two:
	.double 0.2

	.text
	.p2align 4
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save the time-step count and matrix pointers. */
	movq	%rdi, %r12		/* r12 = tsteps remaining */
	movq	%rdx, %r14		/* r14 = source, initially A */
	movq	%rcx, %r15		/* r15 = destination, initially B */

	/* r13 = row stride in bytes, S = 8*n. */
	movq	%rsi, %r13
	salq	$3, %r13

	/*
	 * m = n-2.  Split each row's m interior columns into
	 * r8 = m/4 vector blocks and r9 = m%4 scalar elements.
	 */
	movq	%rsi, %r8
	subq	$2, %r8
	movq	%r8, %r9
	andq	$3, %r9
	shrq	$2, %r8

	vbroadcastsd	.LC_point_two(%rip), %ymm2

.Ltime_loop:
	movq	$2, %rbp		/* Two sweeps per time step. */

.Lsweep_loop:
	movq	%rsi, %rbx
	subq	$2, %rbx		/* rbx = interior rows remaining */
	movq	%r13, %rdi		/* rdi = i*S, initially i = 1 */

.Lrow_loop:
	/* Start at column 1 of the current interior row. */
	leaq	8(%r14,%rdi), %rax	/* source center pointer */
	leaq	8(%r15,%rdi), %rdx	/* destination pointer */
	movq	%rax, %r10
	subq	%r13, %r10		/* source row above */
	movq	%rax, %r11
	addq	%r13, %r11		/* source row below */

	movq	%r8, %rcx
	testq	%rcx, %rcx
	jz	.Lvector_done

.Lvector_loop:
	vmovupd	(%rax), %ymm0		/* center */
	vmovupd	-8(%rax), %ymm1		/* left */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rax), %ymm1		/* right */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r11), %ymm1		/* below */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r10), %ymm1		/* above */
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	addq	$32, %r10
	addq	$32, %r11
	decq	%rcx
	jnz	.Lvector_loop

.Lvector_done:
	movq	%r9, %rcx
	testq	%rcx, %rcx
	jz	.Lrow_done

.Lscalar_loop:
	vmovsd	(%rax), %xmm0		/* center */
	vmovsd	-8(%rax), %xmm1		/* left */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%rax), %xmm1		/* right */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r11), %xmm1		/* below */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r10), %xmm1		/* above */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	addq	$8, %r10
	addq	$8, %r11
	decq	%rcx
	jnz	.Lscalar_loop

.Lrow_done:
	decq	%rbx
	jz	.Lsweep_done
	addq	%r13, %rdi		/* Advance to the next row. */
	jmp	.Lrow_loop

.Lsweep_done:
	/* A->B is followed by B->A; then restore that order for next step. */
	xchgq	%r14, %r15
	decq	%rbp
	jnz	.Lsweep_loop

	decq	%r12
	jnz	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
