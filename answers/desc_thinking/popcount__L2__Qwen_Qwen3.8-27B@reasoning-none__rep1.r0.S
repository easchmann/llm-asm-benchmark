	.file	"popcount.s"
	.text
	.globl	popcount
	.type	popcount, @function
	.align 16
popcount:
	# Arguments:
	# %rdi = n
	# %rsi = a
	# %rdx = counts
	#
	# We need to compute counts[i] = popcount(a[i]) for i in [0, n)
	#
	# We'll process elements in chunks. Since we can use AVX2, we can process
	# multiple 64-bit elements at once. But popcount is not a simple vector op.
	#
	# One approach: process one element at a time, using a sequence of bit-counting
	# operations. For a single 64-bit value, we can use:
	#   movq  %rax, %rax
	#   movq  $0x5555555555555555, %rbx
	#   andq  %rbx, %rax
	#   subq  %rax, %rax  -- no, this doesn't work directly for 64-bit
	#
	# Actually, a standard bit count for a 64-bit integer can be done with:
	#   count = 0
	#   while (n) { count += n & 1; n >>= 1; }
	# But that's a loop of up to 64 iterations, which is slow.
	#
	# Better: use the standard "bit count" algorithm with shifts and masks:
	#   n = n - ((n >> 1) & 0x5555555555555555)
	#   n = (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333)
	#   n = (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
	#   n = n + (n >> 8)
	#   n = n + (n >> 16)
	#   n = n + (n >> 32)
	#   result = n & 0x3F
	#
	# This is 6 operations + 1 mask = 7 operations per element. For n elements,
	# that's 7n operations. For large n, this might be slow, but it's straightforward.
	#
	# Alternatively, we can use a lookup table for bytes:
	#   count = table[n & 0xFF] + table[(n >> 8) & 0xFF] + ... + table[(n >> 56) & 0xFF]
	# This requires 8 lookups and 7 additions per element, plus 8 shifts/and operations.
	# That's about 16 operations per element, worse than the above.
	#
	# Another option: use PEXT or POPCNT instructions. POPCNT gives the count of 1s in
	# a 64-bit register directly! That's the best approach.
	#
	# POPCNT is available in SSE4.2 and later, which is widely available.
	# We can just use:
	#   for i in 0..n-1:
	#       movq a+i*8, %rax
	#       popcnt %rax, %rax
	#       movq %rax, counts+i*8
	#
	# This is simple and efficient. Let's use this approach.
	#
	# We'll use a loop with index i from 0 to n-1.
	#
	# Prologue:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%rcx
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# %rdi = n, %rsi = a, %rdx = counts
	movq	%rdi, %r10		# r10 = n
	leaq	(%rdx), %r11		# r11 = counts pointer (start)
	movq	%rsi, %rcx		# rcx = a pointer (start)
	movq	$0, %rax		# rax = i = 0

	.Lloop:
	cmpq	%r10, %rax
	jge		.Ldone

	# Load a[i]
	movq	(%rcx, %rax, 8), %rbx

	# Count bits
	popcnt	%rbx, %rbx

	# Store to counts[i]
	movq	%rbx, (%r11, %rax, 8)

	# i++
	incl	%rax
	jmp		.Lloop

	.Ldone:
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%rcx
	popq	%rbx
	popq	%rbp
	ret

	.size	popcount, .-popcount
	.section	.note.GNU-stack,"",@progbits
