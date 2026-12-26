# void prefix_sum(long n, const long *a, long *out)
# out[i] = a[0] + a[1] + ... + a[i]  (inclusive prefix sum)
# System V AMD64: n = rdi, a = rsi, out = rdx

	.text
	.globl prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xor	%eax, %eax          # rax = 0, running sum
	xor	%ecx, %ecx          # rcx = 0, index i
.Lloop:
	cmp	%rdi, %rcx
	jge	.Ldone
	mov	(%rsi,%rcx,8), %r8  # r8 = a[i]
	add	%r8, %rax           # rax += a[i]
	mov	%rax, (%rdx,%rcx,8) # out[i] = rax
	inc	%rcx
	jmp	.Lloop
.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
