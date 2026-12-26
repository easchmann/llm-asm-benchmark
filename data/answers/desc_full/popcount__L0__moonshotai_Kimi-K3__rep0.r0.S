	.text
	.globl	popcount
	.type	popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n
#   rsi = a
#   rdx = counts
#
# Uses the classic branch-free SWAR bit-parallel population count on each
# 64-bit element.  Only baseline x86-64 integer instructions are used.

popcount:
	pushq	%rbx

	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

	xorl	%ecx, %ecx		# i = 0
	cmpq	%rdi, %rcx
	jge	.Ldone			# (n >= 1 per spec, but stay safe)

.Lloop:
	movq	(%rsi,%rcx,8), %rax	# v = a[i]

	# v = v - ((v >> 1) & 0x5555555555555555)
	movq	%rax, %rbx
	shrq	$1, %rbx
	andq	%r8, %rbx
	subq	%rbx, %rax

	# v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
	movq	%rax, %rbx
	andq	%r9, %rbx
	shrq	$2, %rax
	andq	%r9, %rax
	addq	%rbx, %rax

	# v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
	movq	%rax, %rbx
	shrq	$4, %rbx
	addq	%rbx, %rax
	andq	%r10, %rax

	# count = (v * 0x0101010101010101) >> 56
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx,%rcx,8)	# counts[i] = count

	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	popq	%rbx
	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
