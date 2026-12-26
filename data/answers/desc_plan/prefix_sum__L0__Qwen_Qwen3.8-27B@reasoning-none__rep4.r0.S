	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# System V ABI:
	# rdi = n
	# rsi = a
	# rdx = out

	mov     r8, rsi       # r8 = pointer to a
	mov     r9, rdx       # r9 = pointer to out
	mov     rax, 0        # i = 0
	mov     rbx, 0        # s = 0

.Lloop:
	cmp     rax, rdi
	je      .Lend

	# s += a[i]
	mov     rcx, (r8, rax, 8)
	add     rbx, rcx

	# out[i] = s
	mov     (r9, rax, 8), rbx

	inc     rax
	jmp     .Lloop

.Lend:
	ret

	.size prefix_sum, .-prefix_sum
