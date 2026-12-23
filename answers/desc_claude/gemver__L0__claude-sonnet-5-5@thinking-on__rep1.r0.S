	.text
	.globl gemver
	.type gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	# after two pushes, stack args are at 24(%rsp)=w, 32=x, 40=y, 48=z
	movq	%rsi, %r11              # A base
	leaq	(,%rdi,8), %r10         # row stride in bytes
	movq	%rsi, %rbx              # row pointer
	xorl	%eax, %eax              # i
.L1i:
	vmovsd	(%rdx,%rax,8), %xmm2    # u1[i]
	vmovsd	(%r8,%rax,8), %xmm3     # u2[i]
	xorl	%r12d, %r12d            # j
.L1j:
	vmovsd	(%rcx,%r12,8), %xmm4    # v1[j]
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%rbx,%r12,8), %xmm4, %xmm4
	vmovsd	(%r9,%r12,8), %xmm5     # v2[j]
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx,%r12,8)
	incq	%r12
	cmpq	%rdi, %r12
	jl	.L1j
	addq	%r10, %rbx
	incq	%rax
	cmpq	%rdi, %rax
	jl	.L1i

	# x[i] += beta*A[j*n+i]*y[j]; then x[i] += z[i]
	movq	32(%rsp), %rdx          # x
	movq	40(%rsp), %rcx          # y
	movq	48(%rsp), %r8           # z
	xorl	%eax, %eax              # i
.L2i:
	vmovsd	(%rdx,%rax,8), %xmm2
	leaq	(%r11,%rax,8), %rbx     # &A[0*n+i]
	xorl	%r12d, %r12d            # j
.L2j:
	vmulsd	(%rbx), %xmm1, %xmm4    # beta*A
	vmulsd	(%rcx,%r12,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	addq	%r10, %rbx
	incq	%r12
	cmpq	%rdi, %r12
	jl	.L2j
	vaddsd	(%r8,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.L2i

	# w[i] += alpha*A[i*n+j]*x[j]
	movq	24(%rsp), %r8           # w
	movq	%r11, %rbx              # row pointer
	xorl	%eax, %eax              # i
.L3i:
	vmovsd	(%r8,%rax,8), %xmm2
	xorl	%r12d, %r12d            # j
.L3j:
	vmulsd	(%rbx,%r12,8), %xmm0, %xmm4   # alpha*A
	vmulsd	(%rdx,%r12,8), %xmm4, %xmm4   # *x[j]
	vaddsd	%xmm4, %xmm2, %xmm2
	incq	%r12
	cmpq	%rdi, %r12
	jl	.L3j
	vmovsd	%xmm2, (%r8,%rax,8)
	addq	%r10, %rbx
	incq	%rax
	cmpq	%rdi, %rax
	jl	.L3i

	popq	%r12
	popq	%rbx
	ret
	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
