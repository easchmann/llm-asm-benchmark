	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# Save callee-saved registers we will use
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Set up registers
	movq %rdi, %r12       # r12 = n
	movq %rsi, %r13       # r13 = data
	movq %rdx, %r14       # r14 = nbins
	movq %rcx, %r15       # r15 = hist

	# Zero out hist[0..nbins-1]
	# Use SSE2 to zero 4 longs (32 bytes) at a time
	movq %r14, %rax
	shrq $2, %rax         # rax = nbins / 4
	jz .Lzero_scalar_start

	movq %rax, %r8        # r8 = loop counter for 32-byte chunks
	pxor %xmm0, %xmm0

.Lzero_vec_loop:
	movdqu %xmm0, 0(%r15)
	movdqu %xmm0, 32(%r15)
	addq $64, %r15
	decq %r8
	jnz .Lzero_vec_loop

.Lzero_scalar_start:
	# Handle remaining elements: nbins % 4
	movq %r14, %rax
	andq $3, %rax         # rax = nbins % 4
	jz .Lzero_done
.Lzero_tail:
	movq $0, (%r15)
	addq $8, %r15
	decq %rax
	jnz .Lzero_tail

.Lzero_done:

	# Main loop: for i = 0; i < n; i++: hist[data[i]]++
	# Process elements one at a time in a simple loop
	movq %r12, %rax       # rax = n (loop counter)
	jz .Ldone

.Lmain_loop:
	movq (%r13), %rcx     # rcx = data[i]
	incq (%r15,%rcx,8)    # hist[data[i]]++
	addq $8, %r13
	decq %rax
	jnz .Lmain_loop

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size histogram, .-histogram
