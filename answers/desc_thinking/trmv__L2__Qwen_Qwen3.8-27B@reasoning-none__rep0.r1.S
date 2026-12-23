	.text
	.globl trmv
	.type trmv, @function

trmv:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11

	# Save arguments
	movq %rdi, %rbx      # n
	movq %rsi, %r12      # L
	movq %rdx, %r13      # x
	movq %rcx, %r14      # y

	# i = 0
	movq $0, %r15

.L_outer:
	cmpq %rbx, %r15
	jge .L_done

	# row_ptr = L + i * n
	movq %rbx, %rax
	imulq %r15, %rax
	addq %r12, %rax      # rax = &L[i][0]

	# sum = L[i][0] * x[0]
	movsd 0(%r13), %xmm0     # x[0]
	movsd (%rax), %xmm1      # L[i][0]
	mulsd %xmm0, %xmm1
	movapd %xmm1, %xmm2      # xmm2 = running sum

	# j = 1
	movq $1, %r11

.L_inner:
	cmpq %r15, %r11
	jge .L_store

	# Compute address of L[i][j] = L + (i*n + j) * 8
	movq %r15, %rax
	imulq %rbx, %rax
	addq %r11, %rax
	shlq $3, %rax
	addq %r12, %rax          # rax = &L[i][j]

	# Load L[i][j]
	movsd (%rax), %xmm1

	# Compute address of x[j] = x + j * 8
	movq %r11, %rax
	shlq $3, %rax
	addq %r13, %rax          # rax = &x[j]

	# Load x[j]
	movsd (%rax), %xmm0

	# xmm1 = L[i][j] * x[j]
	mulsd %xmm0, %xmm1

	# xmm2 = xmm2 + xmm1
	addsd %xmm1, %xmm2

	incq %r11
	jmp .L_inner

.L_store:
	# Store y[i] = sum
	movapd %xmm2, %xmm0
	movq %r15, %rax
	shlq $3, %rax
	addq %r14, %rax
	movsd %xmm0, (%rax)     # y[i] = sum

	incq %r15
	jmp .L_outer

.L_done:
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size trmv, .-trmv
