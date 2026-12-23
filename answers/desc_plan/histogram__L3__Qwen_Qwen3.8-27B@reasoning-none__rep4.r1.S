	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Prologue: save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11

	# Save arguments to callee-saved / stable registers
	movq %rdi, %r11        # n
	movq %rsi, %rbx        # data
	movq %rdx, %r14        # nbins
	movq %rcx, %r12        # hist

	# --- Phase 1: Zero-initialize hist[0..nbins-1] ---
	# Use SSE2 to zero 4 longs (32 bytes) at a time.
	cmpq $4, %r14
	jb .zero_scalar        # if nbins < 4, just do scalar

	# Vector part
	pxor %xmm0, %xmm0      # zero vector
	movq %r14, %r15        # r15 = nbins
	shrq $2, %r15          # r15 = nbins / 4 (number of 32-byte chunks)
	xorq %r13, %r13        # r13 = offset in elements (starts at 0)

.zero_vec_loop:
	testq %r15, %r15
	jle .zero_vec_done
	movdqu %xmm0, (%r12, %r13, 8)   # store 4 zeros at hist + r13*8
	addq $4, %r13
	decq %r15
	jmp .zero_vec_loop

.zero_vec_done:
	# Handle remainder (nbins % 4)
	movq %r14, %r15
	andq $3, %r15          # r15 = nbins % 4

.zero_rem:
	testq %r15, %r15
	jle .zero_done
	movq $0, (%r12, %r13, 8)
	addq $1, %r13
	decq %r15
	jmp .zero_rem

.zero_scalar:
	# nbins < 4, just zero nbins elements
	xorq %r13, %r13
.zero_scalar_loop:
	cmpq %r13, %r14
	jge .zero_done
	movq $0, (%r12, %r13, 8)
	incq %r13
	jmp .zero_scalar_loop

.zero_done:

	# --- Phase 2: Count loop ---
	xorq %r8, %r8           # i = 0
	cmpq $0, %r11
	je .done               # if n == 0, skip

.count_loop:
	movq (%rbx, %r8, 8), %r10    # r10 = data[i]
	leaq (%r12, %r10, 8), %r9    # r9 = &hist[data[i]]
	incq (%r9)                     # hist[data[i]]++
	incq %r8
	cmpq %r8, %r11
	jl .count_loop

.done:
	# Epilogue: restore registers
	popq %r11
	popq %r10
	popq %r9
	popq %r8
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size histogram, .-histogram
	.section .note.GNU-stack, "", @progbits
