	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	# rdi=tsteps, rsi=n, rdx=A, rcx=B
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Reserve aligned scratch region
	subq	$96, %rsp
	andq	$-32, %rsp

	# constants
	movabsq	$0x3FC0000000000000, %rax   # 0.125
	movq	%rax, 0(%rsp)
	movabsq	$0x3FD0000000000000, %rax   # 0.25
	movq	%rax, 8(%rsp)
	vbroadcastsd 0(%rsp), %ymm15       # 0.125
	vbroadcastsd 8(%rsp), %ymm14       # 0.25

	# permanent data
	movq	%rsi, %rbx                   # n
	leaq	(,%rsi,8), %r12              # row_stride = n*8
	imulq	%rsi, %r12                   # n*n*8 -- oops
