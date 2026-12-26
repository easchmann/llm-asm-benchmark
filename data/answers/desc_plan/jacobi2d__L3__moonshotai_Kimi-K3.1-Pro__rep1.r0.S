	.section .rodata
	.p2align 3
.LC0:
	.double 0.2

	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12              # time steps remaining
	leaq	-2(%rsi), %r13          # R = n - 2
	leaq	(,%rsi,8), %r14         # row stride in bytes
	movq	%r13, %rbp
	shrq	$2, %rbp                # Q = R / 4
	movq	%r13, %rsi
	andq	$3, %rsi                # M = R % 4
	movq	%rdx, %r15              # current source: A
	movq	%rcx, %rbx              # current destination: B
	vbroadcastsd	.LC0(%rip), %ymm15

.Ltime_step:
	movl	$2, %edi                # two sweeps per time step

.Lsweep:
	leaq	8(%r15,%r14), %rdx      # source element (1,1)
	leaq	8(%rbx,%r14), %rcx      # destination element (1,1)
	movq	%r13, %r11              # interior rows remaining

.Lrow:
	movq	%rdx, %r8               # source cursor
	movq	%rcx, %r9               # destination cursor
	movq	%rbp, %rax
	testq	%rax, %rax
	je	.Ltail_start

.Lvector_loop:
	vmovupd	(%r8), %ymm0            # centre
	vmovupd	-8(%r8), %ymm1          # left
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%r8), %ymm1           # right
	vaddpd	%ymm1, %ymm0, %ymm0

	movq	%r8, %r10
	subq	%r14, %r10
	vmovupd	(%r10), %ymm1           # up
	vaddpd	%ymm1, %ymm0, %ymm0

	leaq	(%r8,%r14), %r10
	vmovupd	(%r10), %ymm1           # down
	vaddpd	%ymm1, %ymm0, %ymm0

	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jne	.Lvector_loop

.Ltail_start:
	movq	%rsi, %rax
	testq	%rax, %rax
	je	.Lrow_done

.Lscalar_loop:
	vmovsd	(%r8), %xmm0            # centre
	vmovsd	-8(%r8), %xmm1          # left
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	8(%r8), %xmm1           # right
	vaddsd	%xmm1, %xmm0, %xmm0

	movq	%r8, %r10
	subq	%r14, %r10
	vmovsd	(%r10), %xmm1           # up
	vaddsd	%xmm1, %xmm0, %xmm0

	leaq	(%r8,%r14), %r10
	vmovsd	(%r10), %xmm1           # down
	vaddsd	%xmm1, %xmm0, %xmm0

	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)

	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jne	.Lscalar_loop

.Lrow_done:
	addq	%r14, %rdx
	addq	%r14, %rcx
	decq	%r11
	jne	.Lrow

	movq	%r15, %r10              # exchange source and destination
	movq	%rbx, %r15
	movq	%r10, %rbx

	decq	%rdi
	jne	.Lsweep
	decq	%r12
	jne	.Ltime_step

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
