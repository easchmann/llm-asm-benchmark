	.section .rodata
	.p2align 3
.LC_0_2:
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

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq	%rdi, %r9		# remaining time steps
	movq	%rsi, %r8		# n
	leaq	-2(%rsi), %r10		# number of interior rows/columns
	movq	%rsi, %r11
	shlq	$3, %r11		# row size in bytes

	movq	%rdx, %rbx		# source, initially A
	movq	%rcx, %rbp		# destination, initially B
	vbroadcastsd	.LC_0_2(%rip), %ymm15

.Ltime_loop:
	movl	$2, %esi		# A -> B, then B -> A

.Lpass_loop:
	# Start at row 1, column 1.
	leaq	8(%rbx,%r11), %r12	# source current row
	leaq	8(%rbp,%r11), %r13	# destination current row
	movq	%r12, %r14
	subq	%r11, %r14		# source row i-1
	movq	%r12, %r15
	addq	%r11, %r15		# source row i+1
	movq	%r10, %rdi		# interior rows remaining

.Lrow_loop:
	xorl	%ecx, %ecx		# column offset from column 1
	movq	%r10, %rax
	andq	$-4, %rax		# vectorized element count

.Lvector_loop:
	cmpq	%rax, %rcx
	jae	.Lscalar_test

	vmovupd	(%r12,%rcx,8), %ymm0		# center
	vaddpd	-8(%r12,%rcx,8), %ymm0, %ymm0	# left
	vaddpd	8(%r12,%rcx,8), %ymm0, %ymm0	# right
	vaddpd	(%r15,%rcx,8), %ymm0, %ymm0	# row i+1
	vaddpd	(%r14,%rcx,8), %ymm0, %ymm0	# row i-1
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rcx,8)

	addq	$4, %rcx
	jmp	.Lvector_loop

.Lscalar_test:
	cmpq	%r10, %rcx
	jae	.Lrow_done

.Lscalar_loop:
	vmovsd	(%r12,%rcx,8), %xmm0
	vaddsd	-8(%r12,%rcx,8), %xmm0, %xmm0
	vaddsd	8(%r12,%rcx,8), %xmm0, %xmm0
	vaddsd	(%r15,%rcx,8), %xmm0, %xmm0
	vaddsd	(%r14,%rcx,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rcx,8)

	incq	%rcx
	cmpq	%r10, %rcx
	jb	.Lscalar_loop

.Lrow_done:
	addq	%r11, %r12
	addq	%r11, %r13
	addq	%r11, %r14
	addq	%r11, %r15
	decq	%rdi
	jnz	.Lrow_loop

	# Alternate source and destination for the second half-step.
	xchgq	%rbx, %rbp
	decq	%rsi
	jnz	.Lpass_loop

	decq	%r9
	jnz	.Ltime_loop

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
