	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv,@function
trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx      # n
	movq	%rsi, %r12      # L
	movq	%rdx, %r13      # x
	movq	%rcx, %r14      # y

	movq	$0, %r15        # row counter i
	jmp	.Lrow_check

.Lrow_loop:
	# r15 = i (current row)
.Lrow_check:
	cmpq	%rbx, %r15
	jge	.Ldone

	# Start row i
	movq	%r15, %rax
	imulq	%rbx, %rax       # rax = i * n
	lea	(%r12, %rax, 8), %r8  # r8 = &L[i][0]

	vxorpd	%xmm0, %xmm0, %xmm0     # accumulator = 0
	movq	$0, %r9            # j

.Lscalar_inner:
	cmpq	%r15, %r9
	jg	.Lscalar_inner_done
	leaq	(%r8, %r9, 8), %rax
	vmovsd	(%rax), %xmm1
	leaq	(%r13, %r9, 8), %rdx
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar_inner

.Lscalar_inner_done:
	leaq	(%r14, %r15, 8), %rax
	vmovsd	%xmm0, (%rax)

	incq	%r15
	jmp	.Lrow_check

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
