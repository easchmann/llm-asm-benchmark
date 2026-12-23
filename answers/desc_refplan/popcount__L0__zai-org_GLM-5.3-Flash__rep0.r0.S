# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n in %rdi, a in %rsi, counts in %rdx

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# Load the SWAR masks once
	movabsq $0x5555555555555555, %r8   # 01-mask
	movabsq $0x3333333333333333, %r9   # 0011-mask
	movabsq $0x0F0F0F0F0F0F0F0F, %r10  # 00001111-mask
	movabsq $0x0101010101010101, %r11  # multiplier

.Lloop:
	# v = a[i]
	movq    (%rsi), %rax

	# v = v - ((v >> 1) & 0x5555...)   -> 2-bit field popcounts
	movq    %rax, %rcx
	shrq    $1, %rcx
	andq    %r8, %rcx
	subq    %rcx, %rax

	# v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  -> 4-bit field popcounts
	movq    %rax, %rcx
	shrq    $2, %rcx
	andq    %r9, %rax
	andq    %r9, %rcx
	addq    %rcx, %rax

	# v = (v + (v >> 4)) & 0x0F0F...   -> 8-bit field popcounts
	movq    %rax, %rcx
	shrq    $4, %rcx
	addq    %rcx, %rax
	andq    %r10, %rax

	# v = (v * 0x0101...) >> 56        -> total popcount in top byte
	imulq   %r11, %rax
	shrq    $56, %rax

	# counts[i] = v
	movq    %rax, (%rdx)

	# advance pointers, decrement counter
	addq    $8, %rsi
	addq    $8, %rdx
	decq    %rdi
	jnz     .Lloop

	ret
	.size popcount, .-popcount
