	.globl trmm
	.text

trmm:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	movq %rdi, %r12          # m
	movq %rsi, %r13          # n

	xorq %r14, %r14          # i = 0
.Li_loop:
	cmpq %r12, %r14
	jge .Ldone

	xorq %r15, %r15          # j = 0
.Lj_loop:
	cmpq %r13, %r15
	jge .Lnext_i

	# index = i*n + j
	movq %r14, %rax
	imulq %r13, %rax
	addq %r15, %rax
	leaq (%rcx,%rax,8), %rbx # rbx = &B[i*n+j]

	movsd (%rbx), %xmm1      # load B[i*n+j]

	# k = i+1
	movq %r14, %rbp
	incq %rbp
.Lk_loop:
	cmpq %r12, %rbp
	jge .Lscale

	# A[k*m + i]
	movq %rbp, %rax
	imulq %r12, %rax
	addq %r14, %rax
	movsd (%rdx,%rax,8), %xmm2

	# B[k*n + j]
	movq %rbp, %rax
	imulq %r13, %rax
	addq %r15, %rax
	movsd (%rcx,%rax,8), %xmm3

	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1

	incq %rbp
	jmp .Lk_loop

.Lscale:
	mulsd %xmm0, %xmm1
	movsd %xmm1, (%rbx)

	incq %r15
	jmp .Lj_loop

.Lnext_i:
	incq %r14
	jmp .Li_loop

.Ldone:
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
