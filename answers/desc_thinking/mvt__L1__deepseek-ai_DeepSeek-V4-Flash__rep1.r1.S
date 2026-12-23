	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	movq %rdi, %r10          # n
	movq %rsi, %r11          # x1
	movq %rdx, %r12          # x2
	movq %rcx, %r13          # y_1
	movq %r8,  %r14          # y_2
	movq %r9,  %r15          # A

	# Phase 1: x1[i] += sum_j A[i*n+j]*y_1[j]
	xorq %rbx, %rbx          # i = 0
.L1_outer:
	cmpq %r10, %rbx          # i < n?
	jge .L1_end

	# Compute address of A row i: A + i*n*8
	movq %rbx, %rax
	imulq %r10, %rax         # i*n
	shlq $3, %rax            # *8
	addq %r15, %rax          # row pointer

	# Pointer to x1[i]
	movq %r11, %rcx
	movq %rbx, %rdx
	shlq $3, %rdx            # i*8
	addq %rdx, %rcx          # &x1[i]
	pushq %rcx               # save &x1[i]

	# j loop
	xorq %r9, %r9            # j = 0
	pxor %xmm0, %xmm0        # sum = 0
	pxor %xmm7, %xmm7        # zero for clearing
.L1_inner:
	cmpq %r10, %r9
	jge .L1_inner_done
	# Load A[i*n+j]
	movsd (%rax,%r9,8), %xmm1   # A[i*n+j]
	# Load y_1[j]
	movsd (%r13,%r9,8), %xmm2   # y_1[j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r9
	jmp .L1_inner
.L1_inner_done:
	# Add sum to x1[i]
	popq %rax                # restore &x1[i]
	movsd (%rax), %xmm1
	addsd %xmm0, %xmm1
	movsd %xmm1, (%rax)

	incq %rbx
	jmp .L1_outer
.L1_end:

	# Phase 2: x2[i] += sum_j A[j*n+i]*y_2[j]
	xorq %rbx, %rbx          # i = 0
.L2_outer:
	cmpq %r10, %rbx
	jge .L2_end

	# Pointer to x2[i]
	movq %r12, %rcx
	movq %rbx, %rdx
	shlq $3, %rdx            # i*8
	addq %rdx, %rcx          # &x2[i]
	pushq %rcx               # save &x2[i]

	# j loop
	xorq %r9, %r9
	pxor %xmm0, %xmm0        # sum = 0
.L2_inner:
	cmpq %r10, %r9
	jge .L2_inner_done
	# Compute A[j*n + i] = base + (j*n + i)*8
	movq %r9, %rax
	imulq %r10, %rax         # j*n
	addq %rbx, %rax          # + i
	shlq $3, %rax
	addq %r15, %rax          # pointer to element
	movsd (%rax), %xmm1
	# Load y_2[j]
	movsd (%r14,%r9,8), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	incq %r9
	jmp .L2_inner
.L2_inner_done:
	# Add to x2[i]
	popq %rax                # restore &x2[i]
	movsd (%rax), %xmm1
	addsd %xmm0, %xmm1
	movsd %xmm1, (%rax)

	incq %rbx
	jmp .L2_outer
.L2_end:

	# Restore callee-saved registers
	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
	.size mvt, .-mvt
