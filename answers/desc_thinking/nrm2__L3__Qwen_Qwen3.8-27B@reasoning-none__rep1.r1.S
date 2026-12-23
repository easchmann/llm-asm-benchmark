	.section .text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# double nrm2(long n, const double *x)
	# %rdi = n, %rsi = x, result in %xmm0

	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r14    # n
	mov	%rsi, %r12    # x

	# If n == 0, return 0
	cmp	$0, %r14
	je	.Lret_zero

	# Initialize sum = 0
	pxor	%xmm1, %xmm1      # xmm1 = 0.0

	# Loop counter
	mov	$0, %r13          # i = 0
	mov	%r14, %r15        # n for comparison

.Lloop:
	cmp	%r15, %r13
	je	.Lend_loop

	# Load x[i]
	leaq	(,%r13,8), %rbx
	movsd	(%r12,%rbx), %xmm2

	# sum += x[i] * x[i]
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1

	inc	%r13
	jmp	.Lloop

.Lend_loop:
	# sqrt(sum)
	sqrtsd	%xmm1, %xmm0
	jmp	.Lret

.Lret_zero:
	pxor	%xmm0, %xmm0    # return 0.0

.Lret:
	leave
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
