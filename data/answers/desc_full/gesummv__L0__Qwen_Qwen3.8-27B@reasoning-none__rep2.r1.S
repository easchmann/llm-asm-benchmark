	.text
	.globl	gesummv
	.type	gesummv, @function
	.p2align 4

gesummv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movl	$0, %eax
	movq	8(%rsp), %r15       # y

	# %rdi = n
	# %rsi = alpha
	# %rdx = beta
	# %rcx = A
	# %r8  = B
	# %r9  = tmp

	movq	%rdi, %rbx          # n
	movq	%rcx, %r12          # A
	movq	%r8, %r13           # B
	movq	%r9, %r14           # tmp

	movq	%rsi, %r10          # alpha
	movq	%rdx, %r11          # beta

.Louter:
	cmpq	%rbx, %r15
	jge	.Ldone
	movq	%r15, %r14
	# r14 = i * n
	movq	%rbx, %r14
	imulq	%rbx, %r14         # r14 = i*n

.Linner:
	movq	%r14, %r15
	cmpq	%rbx, %r15
	jge	.Linner_done
	movq	%r13, %r15
	movsd	(%r13, %r15), %xmm1
	movq	%r12, %r13
	movsd	(%r12, %r15), %xmm0
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2
	movq	%r14, %r13
	movsd	(%r13, %r14), %xmm1
	addsd	%xmm1, %xmm3
	imulq	%rbx, %r14
	movq	%r14, %r15
	addq	$1, %r15
	jmp	.Linner
.Linner_done:

.Ldone:
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gesummv, .-gesummv
	.ident	"GCC: (x86_64) gesummv"
