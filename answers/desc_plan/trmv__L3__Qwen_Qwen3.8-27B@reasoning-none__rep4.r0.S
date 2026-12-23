	.text
	.globl trmv
	.p2align 4
trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

	# Set up base pointers
	movq %rsi, %r12    # r12 = base of L
	movq %rdx, %r13    # r13 = base of x
	movq %rcx, %r14    # r14 = base of y

	# Initialize
	movq $0, %rbx       # rbx = i (row index), starting at 0
	movq %r12, %rsi     # rsi = current row pointer in L (starts at L[0])
	movq %rdi, %rax
	imulq $8, %rax       # rax = n * 8 (row stride in bytes)

.L_outer_loop:
	cmpq %rbx, %rdi
	jge .L_done

	# Zero the accumulator
	vzeroupper
	# Actually, we need to keep the YMM accumulator. Let's use vpxor to zero ymm0
	vpxor %ymm0, %ymm0, %ymm0

	# Set up inner loop pointers
	movq %rsi, %r8       # r8 = current position in L row
	movq %r13, %r9       # r9 = current position in x (always starts at x[0])
	leaq 1(%rbx), %r10   # r10 = i + 1 (number of elements in this row's lower triangle)

	# Inner vector loop: process 4 doubles at a time
	# Process main vector blocks
	movq %r10, %rax
	shrq $2, %rax        # rax = r10 / 4 (number of full 4-element blocks)
	cmpq $0, %rax
	je .L_scalar_loop

.L_vector_loop:
	vmovupd (%r8), %ymm1
	vmovupd (%r9), %ymm2
	vfmulpd %ymm1, %ymm2, %ymm0
	addq $32, %r8
	addq $32, %r9
	decq %rax
	jne .L_vector_loop

	# r10 still holds the original count, but we've processed (r10/4)*4 elements
	# Update r10 to remaining
	movq %r10, %rax
	andq $3, %rax
	movq %rax, %r10

.L_scalar_loop:
	cmpq $0, %r10
	jle .L_store_result

.L_scalar_iter:
	vmulsd (%r8), %xmm1
	vaddsd %xmm1, %ymm0, %ymm0
	addq $8, %r8
	addq $8, %r9
	decq %r10
	jg .L_scalar_iter

.L_store_result:
	# Store y[i] = accumulator (first double in ymm0)
	movsd %xmm0, (%r14, %rbx, 8)

	# Update for next iteration
	addq %rax, %rsi      # rsi += n*8 (next row)
	incq %rbx            # i++
	jmp .L_outer_loop

.L_done:
	# Restore callee-saved registers
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
