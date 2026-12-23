	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# %rdi = n, %rsi = L, %rdx = x, %rcx = y

	testq %rdi, %rdi
	je .Lend

	movq %rdi, %r12          # n
	movq %rsi, %r8           # L
	movq %rdx, %r9           # x
	movq %rcx, %r11          # y

	movq $0, %rax            # i = 0

.Louter:
	# Row i = %rax
	# y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

	# Pointer to L[i*n]
	movq %rax, %rbx
	imulq %r12, %rbx
	leaq (%r8, %rbx, 8), %r10   # r10 = &L[i*n]

	# Inner product: length = i+1
	movq %rax, %rcx
	incl %rcx

	# Scalar accumulation
	vxorpd %xmm0, %xmm0, %xmm0

	movq %r10, %r14          # L row pointer
	movq %r9, %r15           # x pointer
	movq %rcx, %r13          # count

.Linner:
	testq %r13, %r13
	jz .Linner_done

	movapd (%r14), %xmm1     # L element
	movapd (%r15), %xmm2     # x element
	vmulpd %xmm2, %xmm1, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

	addq $8, %r14
	addq $8, %r15
	decq %r13
	jmp .Linner

.Linner_done:
	movapd %xmm0, (%r11, %rax, 8)

	incl %rax
	cmpq %rax, %r12
	jl .Louter

.Lend:
	ret

	.size trmv, .-trmv
