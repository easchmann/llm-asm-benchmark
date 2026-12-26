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

	movq %rdi, %rbx        # ni
	movq %rsi, %r12        # nj
	movq %rdx, %r13        # nk
	movq %rcx, %r14        # C
	movq %r8, %r15         # A
	movq %r9, %r10         # B (r10 is caller-saved but ok for our use)

	# Store alpha and beta on stack
	subq $16, %rsp
	movsd %xmm0, (%rsp)    # alpha
	movsd %xmm1, 8(%rsp)   # beta

	# for i = 0; i < ni; i++
	movq $0, %rcx
.Li_loop:
	cmpq %rbx, %rcx
	jge .Ldone

	# for j = 0; j < nj; j++
	movq $0, %rdx
.Lj_loop:
	cmpq %r12, %rdx
	jge .Lnext_i

	# sum = 0
	movsd $0.0, %xmm0

	# for k = 0; k < nk; k++
	movq $0, %r8
.Lk_loop:
	cmpq %r13, %r8
	jge .Lend_k

	# A[i][k] = *(A + (i*nk + k)*8)
	movq %rcx, %rax
	imulq %r13, %rax
	addq %r8, %rax
	shlq $3, %rax
	leaq (%r15, %rax), %rax
	movsd (%rax), %xmm1

	# B[k][j] = *(B + (k*nj + j)*8)
	movq %r8, %rdi
	imulq %r12, %rdi
	addq %rdx, %rdi
	shlq $3, %rdi
	leaq (%r10, %rdi), %rdi
	movsd (%rdi), %xmm2

	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	incl %r8
	jmp .Lk_loop

.Lend_k:
	# C[i][j] = alpha * sum + beta * C[i][j]
	movq %rcx, %rax
	imulq %r12, %rax
	addq %rdx, %rax
	shlq $3, %rax
	leaq (%r14, %rax), %rax

	movsd (%rax), %xmm1         # C[i][j]
	movsd (%rsp), %xmm2         # alpha
	movsd 8(%rsp), %xmm3        # beta

	mulpd %xmm2, %xmm0          # alpha * sum
	mulpd %xmm3, %xmm1          # beta * C[i][j]
	addpd %xmm1, %xmm0          # alpha*sum + beta*C[i][j]

	movsd %xmm0, (%rax)

	incl %rdx
	jmp .Lj_loop

.Lnext_i:
	incl %rcx
	jmp .Li_loop

.Ldone:
	addq $16, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size gemm, .-gemm
