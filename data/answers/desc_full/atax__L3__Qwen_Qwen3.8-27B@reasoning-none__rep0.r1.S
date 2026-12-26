	.text
	.globl atax
	.type atax, @function
	atax:
	# Prologue
	pushq %rbp
	movq %rsp, %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11
	pushq %rbx

	# Arguments (System V calling convention):
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double *)
	# %rcx = x (const double *)
	# %r8  = y (double *)
	# %r9  = tmp (double *)

	# Save arguments into callee-saved or other registers
	movq %rdi, %r12     # m
	movq %rsi, %r13     # n
	movq %rdx, %r14     # A
	movq %rcx, %r15     # x
	movq %r8,  %r11     # y
	movq %r9,  %rbx     # tmp

	# Step 1: Compute tmp = A * x
	# tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j], for i = 0..m-1

	movq $0, %rax       # i = 0

.Lloop1:
	cmpq %r12, %rax
	jge .Lend1

	# i is in %rax
	# Compute dot product of row i of A with x
	# A + i*n is the start of row i
	leaq 0(%r14), %rcx  # rcx = A pointer
	leaq (%r14, %rax, 8), %rcx  # This is wrong for i*n*8
	# Let me compute address properly
	# Row i starts at A + i*n elements, which is A + i*n*8 bytes
	# i*n*8 = (i*8)*n
	movq %rax, %rdx
	shlq $3, %rdx        # rdx = i * 8
	imulq %r13, %rdx     # rdx = i * 8 * n = i * n * 8
	leaq (%r14, %rdx), %rcx  # rcx = &A[i*n]

	pxor %xmm0, %xmm0   # sum = 0.0
	movq $0, %r10       # j = 0

.Linner1:
	cmpq %r13, %r10
	jge .Lend_inner1

	# Load A[i*n + j] and x[j]
	movsd (%rcx, %r10, 8), %xmm1
	movsd (%r15, %r10, 8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %r10
	jmp .Linner1

.Lend_inner1:
	# Store tmp[i] = xmm0
	movsd %xmm0, (%rbx, %rax, 8)

	incq %rax
	jmp .Lloop1

.Lend1:
	# Step 2: Compute y = A^T * tmp
	# y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i], for j = 0..n-1

	movq $0, %rax       # j = 0

.Lloop2:
	cmpq %r13, %rax
	jge .Lend2

	# j is in %rax
	pxor %xmm0, %xmm0   # sum = 0.0
	movq $0, %r10       # i = 0

.Linner2:
	cmpq %r12, %r10
	jge .Lend_inner2

	# A[i*n + j] is at A + (i*n + j)*8 = A + i*n*8 + j*8
	# i*n*8 = (i*8)*n
	movq %r10, %rdx
	shlq $3, %rdx        # rdx = i * 8
	imulq %r13, %rdx     # rdx = i * 8 * n
	leaq (%r14, %rdx), %rcx  # rcx = &A[i*n]
	movsd (%rcx, %rax, 8), %xmm1  # A[i*n + j]
	movsd (%rbx, %r10, 8), %xmm2  # tmp[i]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	incq %r10
	jmp .Linner2

.Lend_inner2:
	# Store y[j] = xmm0
	movsd %xmm0, (%r11, %rax, 8)

	incq %rax
	jmp .Lloop2

.Lend2:

	# Epilogue
	popq %rbx
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size atax, .-atax
