	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Save callee-saved registers
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load arguments
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A

	movq %rdi, %r10          # n
	movq %rsi, %r11          # x1
	movq %rdx, %r12          # x2
	movq %rcx, %r13          # y_1
	movq %r8,  %r14          # y_2
	movq %r9,  %r15          # A

	# rbx will be used for loop counters
	movq %r10, %rbx          # i (row/col index)

	# Phase 1: x1[i] += sum_j A[i*n+j]*y_1[j]
	xorq %r8, %r8            # i = 0 (use r8 for i, since r8 was saved)
.L1_outer:
	cmpq %rbx, %r8           # i < n?
	jge .L1_end

	# compute address of A row i: A + i*n*8
	movq %r8, %rax
	imulq %r10, %rax         # i*n
	salq $3, %rax            # *8
	addq %r15, %rax          # row pointer

	# pointer to x1[i]
	movq %r11, %rcx
	shlq $3, %r8
	addq %r8, %rcx           # &x1[i]
	movq %rcx, -8(%rbp)      # temporarily store &x1[i]
	shlq $3, %r8
	subq %r8, %rcx           # restore r8 (not really needed, but just to be clean)

	# j loop
	xorq %r9, %r9            # j = 0
	pxor %xmm0, %xmm0        # sum = 0
.L1_inner:
	cmpq %r10, %r9
	jge .L1_inner_done
	# load A[i*n+j] (row pointer already in rax)
	movsd (%rax,%r9,8), %xmm1   # A[i*n+j]
	# load y_1[j]
	movsd (%r13,%r9,8), %xmm2   # y_1[j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r9
	jmp .L1_inner
.L1_inner_done:
	# add sum to x1[i]
	movq -8(%rbp), %rax
	movsd (%rax), %xmm1
	addsd %xmm0, %xmm1
	movsd %xmm1, (%rax)
	incq %r8
	jmp .L1_outer
.L1_end:

	# Phase 2: x2[i] += sum_j A[j*n+i]*y_2[j]
	xorq %r8, %r8            # i = 0
.L2_outer:
	cmpq %rbx, %r8
	jge .L2_end

	# pointer to x2[i]
	movq %r12, %rcx
	shlq $3, %r8
	addq %r8, %rcx
	movq %rcx, -8(%rbp)      # store &x2[i]
	shlq $3, %r8
	subq %r8, %rcx           # restore r8

	# j loop
	xorq %r9, %r9
	pxor %xmm0, %xmm0        # sum = 0
.L2_inner:
	cmpq %r10, %r9
	jge .L2_inner_done
	# compute A[j*n + i] = base + (j*n + i)*8
	# compute j*n + i
	movq %r9, %rax
	imulq %r10, %rax         # j*n
	addq %r8, %rax           # + i
	salq $3, %rax
	addq %r15, %rax          # pointer to element
	movsd (%rax), %xmm1
	# load y_2[j]
	movsd (%r14,%r9,8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r9
	jmp .L2_inner
.L2_inner_done:
	# add to x2[i]
	movq -8(%rbp), %rax
	movsd (%rax), %xmm1
	addsd %xmm0, %xmm1
	movsd %xmm1, (%rax)
	incq %r8
	jmp .L2_outer
.L2_end:

	# restore registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size mvt, .-mvt
