	.text
	.globl gemm
	.type gemm, @function

gemm:
	# %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta, %rcx=C, %r8=A, %r9=B
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	movq %rdi, %rbx        # ni
	movq %rsi, %r12        # nj
	movq %rdx, %r13        # nk
	movq %rcx, %r14        # C
	movq %r8, %r15         # A
	movq %r9, %r10         # B

	# Store alpha and beta on stack
	subq $16, %rsp
	movsd %xmm0, (%rsp)    # alpha
	movsd %xmm1, 8(%rsp)   # beta

	# for i = 0; i < ni; i++
	movq $0, %r11
.Li_loop:
	cmpq %rbx, %r11
	jge .Ldone

	# for j = 0; j < nj; j++
	movq $0, %r8
.Lj_loop:
	cmpq %r12, %r8
	jge .Lnext_i

	# sum = 0
	movsd %rsp, %rsp       # noop
	movapd %xmm0, %xmm0    # clear xmm0 (set to 0.0)
	# Actually, use: movapd %xmm0, %xmm0 doesn't zero it. Let's use a proper zero.
	# Use: xorpd %xmm0, %xmm0
	xorpd %xmm0, %xmm0

	# for k = 0; k < nk; k++
	movq $0, %r9
.Lk_loop:
	cmpq %r13, %r9
	jge .Lend_k

	# A[i][k] = *(A + (i*nk + k)*8)
	movq %r11, %rax
	imulq %r13, %rax
	addq %r9, %rax
	leaq (%r15, %rax, 8), %rax
	movsd (%rax), %xmm1

	# B[k][j] = *(B + (k*nj + j)*8)
	movq %r9, %rdi
	imulq %r12, %rdi
	addq %r8, %rdi
	leaq (%r10, %rdi, 8), %rdi
	movsd (%rdi), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %r9
	jmp .Lk_loop

.Lend_k:
	# C[i][j] = alpha * sum + beta * C[i][j]
	movq %r11, %rax
	imulq %r12, %rax
	addq %r8, %rax
	leaq (%r14, %rax, 8), %rax

	movsd (%rax), %xmm1         # C[i][j]
	movsd (%rsp), %xmm2         # alpha
	movsd 8(%rsp), %xmm3        # beta

	mulpd %xmm2, %xmm0          # alpha * sum
	mulpd %xmm3, %xmm1          # beta * C[i][j]
	addpd %xmm1, %xmm0          # alpha*sum + beta*C[i][j]

	movsd %xmm0, (%rax)

	incl %r8
	jmp .Lj_loop

.Lnext_i:
	incl %r11
	jmp .Li_loop

.Ldone:
	addq $16, %rsp
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size gemm, .-gemm
