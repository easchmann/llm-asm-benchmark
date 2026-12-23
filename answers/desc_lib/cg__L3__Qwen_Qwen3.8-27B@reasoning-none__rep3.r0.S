	.file	"cg.s"
	.globl	cg
	.type	cg, @function
	.text
	.p2align 4

cg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	movq	%rdi, %r12		# r12 = nx
	movq	%rsi, %r13		# r13 = ny
	movq	%rdx, %r14		# r14 = nz
	movq	%rcx, %r15		# r15 = iters
	movq	%r8,  %rbx		# rbx = b
	movq	%r9,  %rbp		# rbp = x
	movq	(%rsp+8*10), %r11	# r11 = work (rsp was decremented by 16, so work is at rsp+16+8=24... wait)
