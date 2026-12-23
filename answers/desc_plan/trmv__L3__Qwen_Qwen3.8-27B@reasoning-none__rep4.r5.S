	.text
	.globl trmv
	.p2align 4
trmv:
	# System V AMD64 ABI:
	# rdi = n (long)
	# rsi = L (const double *)
	# rdx = x (const double *)
	# rcx = y (double *)

	# Save callee-saved registers we will use: rbx, r12, r13, r14
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

	# Load base pointers into callee-saved registers
	movq %rsi, %r12      # r12 = base of L
	movq %rdx, %r13      # r13 = base of x
	movq %rcx, %r14      # r14 = base of y

	# Precompute row stride in bytes: n * 8
	movq %rdi, %r10      # r10 = n
	shlq $3, %r10        # r10 = n * 8

	# Initialize outer loop counter
	movq $0, %rbx        # rbx = i (row index)

	# Pointer to current row start in L
	movq %r12, %r15      # r15 = pointer to current row in L

.L_outer_loop:
	cmpq %rdi, %rbx
	jge .L_done

	# Zero the accumulator
	vpxor %xmm0, %xmm0, %xmm0

	# Setup for inner loop
	movq %r15, %r8       # r8 = current position in L row
	movq %r13, %r9       # r9 = current position in x (always starts at x[0])
	leaq 1(%rbx), %r11   # r11 = i + 1 (number of elements in this row's lower triangle)

	# Inner vector loop: process 4 doubles at a time
	cmpq $4, %r11
	jb .L_scalar_loop

.L_vector_loop:
	vmovupd (%r8), %ymm1
	vmovupd (%r9), %ymm2
	vfmulpd %ymm2, %ymm1, %ymm0   # ymm0 += L[j..j+3] * x[j..j+3]
	addq $32, %r8
	addq $32, %r9
	subq $4, %r11
	cmpq $4, %r11
	jge .L_vector_loop

.L_scalar_loop:
	cmpq $0, %r11
	je .L_store_result

.L_scalar_iter:
	vmulsd (%r8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	addq $8, %r8
	addq $8, %r9
	decq %r11
	jg .L_scalar_iter

.L_store_result:
	# Store y[i] = accumulator (result is in lane 0)
	movsd %xmm0, (%r14, %rbx, 8)

	# Update for next iteration
	addq %r10, %r15      # r15 += n*8 (next row)
	incq %rbx            # i++
	jmp .L_outer_loop

.L_done:
	# Restore callee-saved registers
	vzeroupper
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret
