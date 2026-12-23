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

	movq	%rsi, %rbx			/* rbx = n */
	leaq	-1(%rsi), %rbp			/* rbp = n-1: exclusive interior bound */
	leaq	(,%rsi,8), %r15			/* r15 = 8*n: row stride in bytes */
	leaq	(%rdi,%rdi), %r14		/* r14 = 2*tsteps: total pass count */
	leaq	-2(%rsi), %r9
	andq	$-4, %r9
	addq	$1, %r9				/* r9 = 1 + ((n-2) & ~3): vector-loop bound */

	movq	%rdx, %r12			/* r12 = SRC base (initially A) */
	movq	%rcx, %r13			/* r13 = DST base (initially B) */

	vbroadcastsd	.LC0(%rip), %ymm15	/* 0.2 in all four lanes */

	testq	%r14, %r14
	je	.Ldone

	/* One pass: compute DST interior from SRC, then swap SRC/DST. */
.Lpass_loop:
	movq	%r12, %rax			/* rax = &SRC[i-1][0] (row 0 when i=1) */
	leaq	(%r12,%r15), %rdx		/* rdx = &SRC[i][0]   */
	leaq	(%rdx,%r15), %rsi		/* rsi = &SRC[i+1][0] */
	leaq	(%r13,%r15), %rdi		/* rdi = &DST[i][0]   */
	movl	$1, %r8d			/* r8 = i = 1 */

.Lrow_loop:
	cmpq	%rbp, %r8			/* while (i < n-1) */
	jge	.Lpass_end

	movl	$1, %ecx			/* rcx = j = 1 */

	/* Vector part: 4 columns per iteration, j = 1, 5, 9, ... */
.Lvec_loop:
	cmpq	%r9, %rcx
	jge	.Lvec_done
	vmovupd	(%rdx,%rcx,8), %ymm0		/* center        */
	vaddpd	-8(%rdx,%rcx,8), %ymm0, %ymm0	/* + left        */
	vaddpd	8(%rdx,%rcx,8), %ymm0, %ymm0	/* + right       */
	vaddpd	(%rsi,%rcx,8), %ymm0, %ymm0	/* + down (i+1)  */
	vaddpd	(%rax,%rcx,8), %ymm0, %ymm0	/* + up   (i-1)  */
	vmulpd	%ymm15, %ymm0, %ymm0		/* * 0.2         */
	vmovupd	%ymm0, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec_loop
.Lvec_done:

	/* Scalar tail: remaining columns up to j = n-2 */
.Lscalar_loop:
	cmpq	%rbp, %rcx			/* while (j < n-1) */
	jge	.Lscalar_done
	vmovsd	(%rdx,%rcx,8), %xmm0
	vaddsd	-8(%rdx,%rcx,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rcx,8), %xmm0, %xmm0
	vaddsd	(%rsi,%rcx,8), %xmm0, %xmm0
	vaddsd	(%rax,%rcx,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rcx,8)
	addq	$1, %rcx
	jmp	.Lscalar_loop
.Lscalar_done:

	addq	%r15, %rax			/* advance all row pointers by one row */
	addq	%r15, %rdx
	addq	%r15, %rsi
	addq	%r15, %rdi
	addq	$1, %r8
	jmp	.Lrow_loop

.Lpass_end:
	movq	%r12, %r10			/* swap SRC and DST for next pass */
	movq	%r13, %r12
	movq	%r10, %r13
	subq	$1, %r14
	jne	.Lpass_loop

.Ldone:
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
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
