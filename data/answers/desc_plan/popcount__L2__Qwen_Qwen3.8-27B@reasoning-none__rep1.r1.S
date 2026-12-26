	.text
	.globl popcount
	.type popcount, @function

popcount:
	# rdi = n, rsi = a, rdx = counts
	movq  %rdi, %r8          # r8 = remaining element count

	# Main unrolled loop: process 4 elements per iteration
	# while r8 >= 4
1:
	cmpq  $4, %r8
	jb    2f                 # if r8 < 4, jump to tail loop

	movq  (%rsi), %r9
	popcntq %r9, %r9
	movq  %r9, (%rdx)

	movq  8(%rsi), %r10
	popcntq %r10, %r10
	movq  %r10, 8(%rdx)

	movq  16(%rsi), %r11
	popcntq %r11, %r11
	movq  %r11, 16(%rdx)

	movq  24(%rsi), %r11     # Use r11 instead of r12 (callee-saved)
	popcntq %r11, %r11
	movq  %r11, 24(%rdx)

	addq  $32, %rsi
	addq  $32, %rdx
	subq  $4, %r8
	jmp   1b

	# Tail loop: process remaining 0-3 elements
2:
	cmpq  $0, %r8
	je    3f

	movq  (%rsi), %r9
	popcntq %r9, %r9
	movq  %r9, (%rdx)

	addq  $8, %rsi
	addq  $8, %rdx
	decq  %r8
	jmp   2b

3:
	ret

	.size popcount, .-popcount
