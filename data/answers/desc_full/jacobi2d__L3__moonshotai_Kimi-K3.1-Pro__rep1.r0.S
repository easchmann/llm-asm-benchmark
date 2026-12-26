	.section	.rodata
	.p2align	3
.LC_two_tenths:
	.double	0.2

	.text
	.p2align	4
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx              /* Remaining time steps. */
	leaq	-2(%rsi), %r13          /* Interior rows and columns: n - 2. */
	leaq	0(,%rsi,8), %r15        /* Row size in bytes. */
	movq	%r15, %rsi
	negq	%rsi                    /* Negative row size, for upward accesses. */

	movq	%rdx, %r8               /* Source matrix, initially A. */
	movq	%rcx, %r9               /* Destination matrix, initially B. */
	vbroadcastsd	.LC_two_tenths(%rip), %ymm7

.Ltime_loop:
	movl	$2, %ebp                /* A -> B, then B -> A. */

.Lpass_loop:
	/* Point to element (1,1) in the source and destination matrices. */
	leaq	8(%r8,%r15), %r10
	leaq	8(%r9,%r15), %r11
	movq	%r13, %r14              /* Interior rows remaining. */

.Lrow_loop:
	movq	%r10, %rax              /* Current source element. */
	movq	%r11, %rdx              /* Current destination element. */
	movq	%r13, %rcx              /* Interior columns remaining. */

	cmpq	$4, %rcx
	jb	.Lscalar_tail

	.p2align	4
.Lvector_loop:
	/* Four adjacent output elements, using only unaligned AVX loads. */
	vmovupd	(%rax), %ymm0                 /* Centre. */
	vaddpd	-8(%rax), %ymm0, %ymm0        /* Left. */
	vaddpd	8(%rax), %ymm0, %ymm0         /* Right. */
	vaddpd	(%rax,%rsi), %ymm0, %ymm0     /* Up. */
	vaddpd	(%rax,%r15), %ymm0, %ymm0     /* Down. */
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvector_loop

.Lscalar_tail:
	testq	%rcx, %rcx
	jz	.Lrow_done

	.p2align	4
.Lscalar_loop:
	vmovsd	(%rax), %xmm0
	vaddsd	-8(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vaddsd	(%rax,%rsi), %xmm0, %xmm0
	vaddsd	(%rax,%r15), %xmm0, %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jne	.Lscalar_loop

.Lrow_done:
	addq	%r15, %r10
	addq	%r15, %r11
	decq	%r14
	jne	.Lrow_loop

	/* Swap source and destination for the other half of the time step. */
	xchgq	%r8, %r9
	decl	%ebp
	jne	.Lpass_loop

	decq	%rbx
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
