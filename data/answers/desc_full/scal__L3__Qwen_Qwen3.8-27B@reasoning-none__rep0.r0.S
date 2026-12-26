	.text
	.globl scal
	.type scal, @function

scal:
	pushq	%rbp
	movq	%rsp, %rbp
	movq	%rdi, %r8          # r8 = n
	movq	%rcx, %r9          # r9 = x (pointer)
	# %xmm0 already holds a (double)

	cmpq	$8, %r8
	jl	.Lloop

	movapd	%xmm0, %xmm1
	movsd	(%r9), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r9)
	addq	$8, %r9
	decq	%r8
	jmp	.Ldone

.Lloop:
	# use SSE2 loop for the rest
	# process one element at a time
.Lloop_body:
	movsd	(%r9), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r9)
	addq	$8, %r9
	decq	%r8
	jne	.Lloop_body

.Ldone:
	popq	%rbp
	ret

	.size scal, .-scal
