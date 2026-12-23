# void popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
#
# Counts the number of set bits in each 64-bit element of a[] and stores
# the result in counts[], using the classic SWAR (shift-and-mask) method
# in general-purpose registers.
#
# Register usage (System V):
#   rdi -> n        (loop counter, remaining elements)
#   rsi -> a        (advanced by 8 bytes per element)
#   rdx -> counts   (advanced by 8 bytes per element)
#   rax -> current value
#   rcx -> temporary
#   r8  = 0x5555555555555555
#   r9  = 0x3333333333333333
#   r10 = 0x0F0F0F0F0F0F0F0F
#   r11 = 0x0101010101010101
# Only caller-saved registers are used.

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	movabsq $0x5555555555555555, %r8	# alternating 01 mask
	movabsq $0x3333333333333333, %r9	# alternating 0011 mask
	movabsq $0x0f0f0f0f0f0f0f0f, %r10	# alternating 00001111 mask
	movabsq $0x0101010101010101, %r11	# byte-sum multiplier
	testq	%rdi, %rdi
	jz	.Ldone
.Lloop:
	movq	(%rsi), %rax			# v = a[i]

	# v = v - ((v >> 1) & 0x5555...) : per-2-bit field counts (0..2)
	movq	%rax, %rcx
	shrq	$1, %rcx			# logical shift, must count bit 63 too
	andq	%r8, %rcx
	subq	%rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...) : per-4-bit field counts (0..4)
	movq	%rax, %rcx
	andq	%r9, %rax
	shrq	$2, %rcx
	andq	%r9, %rcx
	addq	%rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F... : per-8-bit byte counts (0..8)
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r10, %rax

	# v = (v * 0x0101...) >> 56 : total popcount in the top byte
	imulq	%r11, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx)			# counts[i] = popcount
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop
.Ldone:
	ret
	.size popcount, .-popcount
