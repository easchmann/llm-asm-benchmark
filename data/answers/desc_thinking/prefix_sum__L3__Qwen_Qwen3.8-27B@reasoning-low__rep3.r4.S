	.text
	.code64
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# %rdi = n, %rsi = a, %rdx = out
	xorq    %rax, %rax          # running sum = 0
.Lloop:
	movq    (%rsi), %rcx        # load a[i]
	addq    %rcx, %rax          # sum += a[i]
	movq    %rax, (%rdx)        # out[i] = sum
	addq    $8, %rsi
	addq    $8, %rdx
	decq    %rdi
	jne     .Lloop
	ret

	.size prefix_sum, .-prefix_sum
