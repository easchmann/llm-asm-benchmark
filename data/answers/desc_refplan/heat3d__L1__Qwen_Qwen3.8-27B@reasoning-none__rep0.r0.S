	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r14		# r14 = n
	movq	%r14, %rax
	shlq	$3, %rax		# rax = n * 8
	imulq	%r14, %rax		# rax = n * n * 8
	movq	%rax, %r13		# r13 = n*n*8

	vmovsd	.LC0(%rip), %xmm0
	vbroadcastss	%xmm0, %ymm0	# ymm0 = 0.125

.Louter:
	cmpq	$0, %r12
	je	.Ldone
	decq	%r12

	movq	$1, %r11		# i = 1
	movq	%rsi, %rax
	decq	%rax
	decq	%rax			# rax = n-2

.Liloop:
	cmpq	%r11, %rax
	jg	.Lilend
	addq	$1, %r11

	movq	$1, %r8		# j = 1

.Ljloop:
	cmpq	%r8, %rax
	jg	.Ljend
	addq	$1, %r8

	# Compute source base for (i, j, 0)
	movq	%r11, %rax
	decq	%rax			# rax = i-1 (since i starts at 1, this is i-1)
	# Actually, let me just use i directly.
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = i * n*n*8
	movq	%rdx, %rbp
	addq	%rax, %rbp		# rbp = A + i*n*n*8

	movq	%r8, %rax
	movq	%r13, %r15
	shrq	$3, %r15		# r15 = n (since r13 = n*n*8, r15 = n*n)
	# Wait, that's not right. Let me just compute j*n*8.
	# I'll use n*8 separately.
	
	jmp	.Ljend		# This is getting too complicated in my head. Let me just write it out cleanly.

.Ljend:
	jmp	.Liloop

.Lilend:
	movq	%rdx, %rax
	movq	%rcx, %rdx
	movq	%rax, %rcx
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size heat3d, .-heat3d

	.section .rodata
.LC0:
	.long	1065353216
	.section .text
