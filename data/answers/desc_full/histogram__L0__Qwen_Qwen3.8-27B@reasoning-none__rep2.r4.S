	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# Save callee-saved registers
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Set up registers
	movq %rdi, %r12       # r12 = n
	movq %rsi, %r13       # r13 = data pointer
	movq %rdx, %r14       # r14 = nbins
	movq %rcx, %r15       # r15 = hist pointer

	# Zero out hist[0..nbins-1]
	# Use SSE2 to zero 4 longs (32 bytes) at a time
	movq %r14, %rax
	shrq $2, %rax         # rax = nbins / 4

	# Use a separate pointer for the zeroing walk
	movq %r15, %rcx       # rcx = current write pointer for zeroing

	pxor %xmm0, %xmm0

.Lzero_vec_loop:
	cmpq $0, %rax
	jle .Lzero_scalar_start
	movdqu %xmm0, 0(%rcx)
	movdqu %xmm0, 32(%rcx)
	addq $64, %rcx
	decq %rax
	jg .Lzero_vec_loop

.Lzero_scalar_start:
	# Handle remaining elements: nbins % 4
	movq %r14, %rax
	andq $3, %rax         # rax = nbins % 4
	cmpq $0, %rax
	jle .Lzero_done

.Lzero_tail:
	movq $0, (%rcx)
	addq $8, %rcx
	decq %rax
	jg .Lzero_tail

.Lzero_done:
	# r15 still points to the beginning of hist

	# Main loop: for i = 0; i < n; i++: hist[data[i]]++
	movq %r12, %rax       # rax = n (loop counter)
	cmpq $0, %rax
	jle .Ldone

.Lmain_loop:
	movq (%r13), %rcx     # rcx = data[i]
	incq (%r15,%rcx,8)    # hist[data[i]]++
	addq $8, %r13
	decq %rax
	jg .Lmain_loop

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size histogram, .-histogram
