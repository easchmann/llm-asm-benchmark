	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	movq $0, %rax          # s = 0
	movq $0, %rcx          # i = 0
	jmp .Ltest

.Lloop:
	movq (%rsi,%rcx,8), %r8   # r8 = a[i]
	addq %r8, %rax             # s += a[i]
	movq %rax, (%rdx,%rcx,8)  # out[i] = s
	incq %rcx                  # i++

.Ltest:
	cmpq %rcx, %rdi          # compare i with n
	jl .Lloop                 # if i < n, loop
	ret

	.size prefix_sum, .-prefix_sum
