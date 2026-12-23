	.text
	.globl histogram
	.type histogram, @function
	.p2align 4

histogram:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = data (const long*)
	# %rdx = nbins
	# %rcx = hist (long*)

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Set up pointers and counters
	movq %rsi, %r12        # r12 = current data pointer
	movq %rcx, %r14        # r14 = hist base pointer
	movq %rdx, %r15        # r15 = nbins (for init loop)

	# Compute end of data pointer
	# r13 = data + n * 8
	leaq 0(,%rdi,8), %r13
	addq %rsi, %r13

	# Zero initialize hist[0..nbins-1]
	# Use AVX2 to write 32 bytes (4 longs) at a time
	vpxor %ymm0, %ymm0, %ymm0

	# Main zeroing loop: write 8 longs (64 bytes) per iteration
.Lzero_loop:
	cmpq $8, %r15
	jb .Lzero_tail

	vmovdqa %ymm0, (%r14)
	vmovdqa %ymm0, 32(%r14)
	addq $64, %r14
	subq $8, %r15
	jmp .Lzero_loop

.Lzero_tail:
	# Zero remaining elements (0..7) with scalar stores
	cmpq $0, %r15
	je .Lcount_start

.Lzero_scalar:
	movq $0, (%r14)
	addq $8, %r14
	decq %r15
	jne .Lzero_scalar

.Lcount_start:
	# Main histogram counting loop (scalar)
	# r12 = current data pointer, r13 = end data pointer, r14 = hist base
	cmpq %r13, %r12
	je .Ldone

.Lcount_loop:
	# Load data value (bin index) into rax
	movq (%r12), %rax

	# Compute address: hist + bin_index * 8
	leaq 0(%r14,%rax,8), %rbx

	# Increment hist[bin_index]
	incq (%rbx)

	# Advance data pointer
	addq $8, %r12

	# Loop check
	cmpq %r13, %r12
	jne .Lcount_loop

.Ldone:
	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size histogram, .-histogram
