	.text
	.globl histogram
	.type histogram, @function
	.code32plus

histogram:
	# Prologue: save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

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
	vpxor %xmm0, %xmm0     # zero vector
	movq %r14, %r15        # r15 = nbins
	shr $2, %r15           # r15 = nbins / 4 (number of 32-byte chunks)
	xor %r13, %r13         # index = 0
.zero_vec_loop:
	testq %r15, %r15
	jle .zero_vec_done
	vmovdqu %xmm0, (%r12, %r13, 32)
	incq %r13
	decq %r15
	jmp .zero_vec_loop
.zero_vec_done:
	# Handle remainder (nbins % 4)
	movq %r14, %r15
	andq $3, %r15
	subq %r13, %r15        # r15 = nbins%4 - (nbins/4 * 4) = nbins%4... wait
	# Actually: total zeros done by vector = r13 * 4
	# Remaining = nbins - r13*4
	mulq $4, %r13
	subq %r13, %r14        # r14 = nbins - r13*4 = remainder (0..3)
	cmpq $0, %r14
	je .zero_done
.zero_rem:
	movq $0, (%r12, %r13, 8)
	addq $8, %r13
	decq %r14
	jne .zero_rem
	jmp .zero_done

.zero_scalar:
	# nbins < 4, just zero nbins elements
	xorq %r13, %r13
	cmpq $0, %r14
	je .zero_done
.zero_scalar_loop:
	movq $0, (%r12, %r13, 8)
	incq %r13
	decq %r14
	jne .zero_scalar_loop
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
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size histogram, .-histogram
	.section .note.GNU-stack, "", @progbits
