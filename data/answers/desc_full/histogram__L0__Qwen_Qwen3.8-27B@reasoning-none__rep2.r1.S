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
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11

	# Set up registers
	movq %rdi, %r12       # r12 = n
	movq %rsi, %r13       # r13 = data
	movq %rdx, %r14       # r14 = nbins
	movq %rcx, %r15       # r15 = hist

	# Zero out hist[0..nbins-1]
	# Zero 8 longs (64 bytes) at a time using 2 x 32-byte stores
	# Count of 64-byte chunks
	movq %r14, %rax
	shrq $3, %rax         # rax = nbins / 8
	movq %rax, %r8        # r8 = loop counter for 64-byte chunks
	movq $0, %xmm0
	vmovdqu %xmm0, %xmm1
	jz .Lzero_scalar_start

.Lzero_vec_loop:
	vmovdqu %ymm0, 0(%r15)
	vmovdqu %ymm0, 64(%r15)
	vmovdqu %ymm0, 128(%r15)
	vmovdqu %ymm0, 192(%r15)
	leaq 256(%r15), %r15
	decq %r8
	jnz .Lzero_vec_loop

.Lzero_scalar_start:
	# Handle remaining elements: nbins % 8
	movq %r14, %rax
	andq $7, %rax         # rax = nbins % 8
	jz .Lzero_done
.Lzero_tail:
	movq $0, (%r15)
	addq $8, %r15
	decq %rax
	jnz .Lzero_tail

.Lzero_done:

	# Main loop: for i = 0; i < n; i++: hist[data[i]]++
	# Process 4 elements at a time to reduce loop overhead
	movq %r12, %rax
	shrq $2, %rax         # rax = n / 4
	jz .Lmain_scalar_start

	movq %rax, %r8        # r8 = loop counter
	xorq %rax, %rax       # offset into data in bytes

.Lmain_vec_loop:
	# Load 4 longs from data
	movq 0(%r13,%rax), %r9
	movq 8(%r13,%rax), %r10
	movq 16(%r13,%rax), %r11
	movq 24(%r13,%rax), %r12

	# Increment hist entries
	incq (%r15,%r9,8)
	incq (%r15,%r10,8)
	incq (%r15,%r11,8)
	incq (%r15,%r12,8)

	addq $32, %rax
	decq %r8
	jnz .Lmain_vec_loop

	# Adjust data pointer to point to remaining elements
	# rax currently holds total bytes processed = (n/4)*32
	addq %rax, %r13

.Lmain_scalar_start:
	# Handle remaining elements: n % 4
	movq %r12, %rax
	andq $3, %rax         # rax = n % 4
	jz .Ldone

.Lmain_tail:
	movq (%r13), %r9
	incq (%r15,%r9,8)
	addq $8, %r13
	decq %rax
	jnz .Lmain_tail

.Ldone:
	# Restore callee-saved registers
	popq %r11
	popq %r10
	popq %r9
	popq %r8
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size histogram, .-histogram
