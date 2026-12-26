	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# r14 = hist pointer
	movq %rcx, %r14
	# r12 = data pointer
	movq %rsi, %r12
	# r13 = data end pointer
	leaq 0(,%rdi,8), %rax
	addq %rsi, %rax
	movq %rax, %r13
	# r15 = nbins (for init loop)
	movq %rdx, %r15

	# Zero initialize hist[0..nbins-1]
	# Use AVX2 to write 32 bytes at a time (4 longs)
	# We can write 64 bytes (8 longs) per iteration using two YMM stores

	# Create zero ymm
	vpxor %ymm0, %ymm0, %ymm0

	# Main zeroing loop: while r15 >= 8
.Lzero_loop:
	cmpq $8, %r15
	jb .Lzero_tail
	# Store 64 bytes (8 longs)
	vmovap %ymm0, (%r14)
	vmovap %ymm0, 32(%r14)
	addq $64, %r14
	subq $8, %r15
	jmp .Lzero_loop

.Lzero_tail:
	# r15 is 0..7
	# Zero remaining with scalar or smaller vector
	# Use scalar for simplicity
	cmpq $0, %r15
	je .Lcount_start
.Lzero_scalar:
	movq $0, (%r14)
	addq $8, %r14
	decq %r15
	jne .Lzero_scalar

.Lcount_start:
	# Now count
	# r12 = data current, r13 = data end, r14 = hist base
	# r15 no longer needed
	# Loop while r12 < r13
.Lcount_loop:
	# Load data value into rax (bin index)
	movq (%r12), %rax
	# Compute hist address: hist + bin*8
	leaq 0(%r14,%rax,8), %rbx
	# Increment
	incq (%rbx)
	# Advance data pointer
	addq $8, %r12
	# Loop check
	cmpq %r13, %r12
	jb .Lcount_loop

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size histogram, .-histogram
