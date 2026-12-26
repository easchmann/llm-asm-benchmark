	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Prologue: save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments
	# %rdi: n, %rsi: x1, %rdx: x2, %rcx: y_1, %r8: y_2, %r9: A
	movq %rdi, %r15   # n
	movq %rsi, %rbx   # x1
	movq %rdx, %r12   # x2
	movq %rcx, %r13   # y_1
	movq %r8,  %r14   # y_2
	movq %r9,  %r10   # A base (caller-saved, but we can use it)

	# If n == 0, return (though spec says n >= 1)
	cmpq $0, %r15
	je .Lexit

	# -------------------------------------------------------
	# Loop 1: x1 += A * y_1
	# For each i from 0 to n-1:
	#   x1[i] += sum_{j=0}^{n-1} A[i*n + j] * y_1[j]
	# -------------------------------------------------------
	movq $0, %r11     # i = 0
.Lloop1_outer:
	cmpq %r15, %r11
	jge .Lloop1_done

	# Compute base of row i of A: A + i * n * 8
	# r15 = n, r11 = i
	# We need: A + (i * n * 8)
	# Let's compute offset = i * n * 8
	movq %r11, %rcx
	imulq %r15, %rcx  # rcx = i * n
	salq $3, %rcx     # rcx = i * n * 8
	leaq (%r10, %rcx), %r8   # r8 = pointer to A[i, 0]

	# Initialize scalar accumulator
	vxorpd %xmm0, %xmm0, %xmm0

	# Inner loop over j
	movq $0, %rcx     # j = 0
.Lloop1_inner:
	cmpq %r15, %rcx
	jge .Lloop1_add_x1

	# Load A[i, j] and y_1[j]
	# A[i, j] is at r8 + j*8
	# y_1[j] is at r13 + j*8
	movsd (%r8, %rcx, 8), %xmm1
	movsd (%r13, %rcx, 8), %xmm2

	# Multiply and add
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	addq $1, %rcx
	jmp .Lloop1_inner

.Lloop1_add_x1:
	# Add accumulated sum to x1[i]
	# x1[i] is at rbx + i*8
	movsd (%rbx, %r11, 8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	movsd %xmm1, (%rbx, %r11, 8)

	addq $1, %r11
	jmp .Lloop1_outer

.Lloop1_done:

	# -------------------------------------------------------
	# Loop 2: x2 += A^T * y_2
	# For each i from 0 to n-1:
	#   x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y_2[j]
	# -------------------------------------------------------
	movq $0, %r11     # i = 0
.Lloop2_outer:
	cmpq %r15, %r11
	jge .Lloop2_done

	# Initialize scalar accumulator
	vxorpd %xmm0, %xmm0, %xmm0

	# Inner loop over j
	movq $0, %rcx     # j = 0
.Lloop2_inner:
	cmpq %r15, %rcx
	jge .Lloop2_add_x2

	# Load A[j, i]: address = A + j * n * 8 + i * 8
	# r10 = A, r15 = n, rcx = j, r11 = i
	# offset = j * n * 8 + i * 8
	movq %rcx, %rdx
	imulq %r15, %rdx  # rdx = j * n
	salq $3, %rdx     # rdx = j * n * 8
	addq %r11, %rdx   # rdx = j * n * 8 + i  (wait, i is in r11, but we need i*8)
	# Actually: we need j*n*8 + i*8
	# Let's recompute:
	movq %rcx, %rdx
	imulq %r15, %rdx  # rdx = j * n
	salq $3, %rdx     # rdx = j * n * 8
	movq %r11, %rax
	salq $3, %rax     # rax = i * 8
	addq %rax, %rdx   # rdx = j * n * 8 + i * 8
	leaq (%r10, %rdx), %rdx   # rdx = address of A[j, i]
	movsd (%rdx), %xmm1

	# Load y_2[j]
	movsd (%r14, %rcx, 8), %xmm2

	# Multiply and add
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	addq $1, %rcx
	jmp .Lloop2_inner

.Lloop2_add_x2:
	# Add accumulated sum to x2[i]
	# x2[i] is at r12 + i*8
	movsd (%r12, %r11, 8), %xmm1
	vaddsd %xmm0, %xmm1, %xmm1
	movsd %xmm1, (%r12, %r11, 8)

	addq $1, %r11
	jmp .Lloop2_outer

.Lloop2_done:

	# Epilogue
	vzeroupper

.Lexit:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size mvt, .-mvt
