	.text
	.globl popcount
	.type popcount, @function

popcount:
	# Arguments (System V AMD64 ABI):
	#   rdi = n
	#   rsi = a
	#   rdx = counts

	movq	%rdi, %r11          # r11 = n

.Lmain_loop:
	cmpq	$2, %r11
	jb	.Lmain_loop_done    # if n < 2, skip main loop

	# Load two 64-bit values
	movq	(%rsi), %rax
	movq	8(%rsi), %rcx

	# Popcount
	popcnt %rax, %rax
	popcnt %rcx, %rcx

	# Store
	movq	%rax, (%rdx)
	movq	%rcx, 8(%rdx)

	# Advance
	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %r11

	jmp	.Lmain_loop

.Lmain_loop_done:
	cmpq	$1, %r11
	jb	.Ldone              # if n < 1 (shouldn't happen since n >= 1)

	# Handle single remaining element
	movq	(%rsi), %rax
	popcnt %rax, %rax
	movq	%rax, (%rdx)

.Ldone:
	ret
	.size popcount, .-popcount
