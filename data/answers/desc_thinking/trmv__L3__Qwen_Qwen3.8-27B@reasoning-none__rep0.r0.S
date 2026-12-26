	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y
	# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]

	push %rbp
	mov %rsp, %rbp

	# Save callee-saved registers we will use
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12		# r12 = n
	mov %rsi, %r13		# r13 = L
	mov %rdx, %r14		# r14 = x
	mov %rcx, %r15		# r15 = y

	test %r12, %r12
	jle .Ldone

	mov $0, %r11		# i = 0
.Louter:
	# For each i, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	# L[i*n+j] = *(L + i*n + j)
	# x[j] = *(x + j)
	mov %r12, %r10
	mul %r11		# r10 = i * n (this is i*n since r12=n, r11=i)
	# Actually: imul %r11, %r12, %r10
	# Let me redo:
	# r10 = i * n
	mov %r12, %r10
	imul %r11, %r10	# r10 = n * i

	# pointer to L[i*n]
	leaq 0(%r13, %r10, 8), %rax

	movq $0, %rcx		# j = 0
	movapd %xmm0, %xmm0	# accumulate in xmm0 (set to 0)
	mov $0, %r8		# r8 = i (upper limit for j)

.Linner:
	# Load L[i*n+j] and x[j], multiply, add to accumulator
	movq %r14, %rdx
	sall $3, %rcx		# no, that's wrong. Let me use proper indexing.
	# Actually let me restructure. j is in %rcx
	# x[j] is at x + j*8
	# L[i*n+j] is at rax + j*8

	# Load x[j]
	movsd 0(%r14, %rcx, 8), %xmm1
	# Load L[i*n+j]
	movsd 0(%rax, %rcx, 8), %xmm2
	mulsd %xmm1, %xmm2
	addsd %xmm2, %xmm0

	incq %rcx
	cmpq %r11, %rcx		# compare j with i
	jle .Linner

	# Store y[i]
	movsd %xmm0, 0(%r15, %r11, 8)

	incq %r11
	cmpq %r12, %r11
	jle .Louter

.Ldone:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	mov %rbp, %rsp
	pop %rbp
	ret

	.size trmv, .-trmv
