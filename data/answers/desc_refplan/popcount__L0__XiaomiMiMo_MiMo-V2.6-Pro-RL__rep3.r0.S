	.file	"popcount.S"
	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	# System V: rdi = n, rsi = a, rdx = counts
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

	testq	%rdi, %rdi
	jle	.Ldone

.Lloop:
	movq	(%rsi), %rax		# v = a[i]

	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax		# v -= (v >> 1) & 0x5555...      (2-bit fields)

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax		# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  (4-bit fields)

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax		# v = (v + (v >> 4)) & 0x0F0F... (byte fields)

	imulq	%r11, %rax		# low 64 bits only (NOT mul, that would clobber rdx)
	shrq	$56, %rax		# top byte = total popcount of the element

	movq	%rax, (%rdx)		# counts[i] = c

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
