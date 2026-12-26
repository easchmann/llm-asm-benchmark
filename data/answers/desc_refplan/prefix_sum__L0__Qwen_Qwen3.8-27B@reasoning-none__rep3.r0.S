	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	movl $0, %ecx          # i = 0
	movq $0, %rax          # s = 0
	jmp .Ltest

.Lloop:
	movq (%rsi,%rcx,8), %r8   # r8 = a[i]
	addq %r8, %rax             # s += a[i]
	movq %rax, (%rdx,%rcx,8)  # out[i] = s
	incl %ecx                  # i++

.Ltest:
	cmpq %rcx, %rdi          # compare i with n
	jl .Lloop                 # if i < n, loop
	ret

	.size prefix_sum, .-prefix_sum
