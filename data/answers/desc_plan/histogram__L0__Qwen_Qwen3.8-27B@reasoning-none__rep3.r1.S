	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Move arguments to callee-saved registers
	movq %rdi, %r12   # r12 = n
	movq %rsi, %r14   # r14 = data
	movq %rdx, %r13   # r13 = nbins
	movq %rcx, %r15   # r15 = hist

	# ============================================
	# Phase 1: Zero out hist array
	# ============================================

	# Use a separate pointer (rdx) for zeroing to preserve r15
	movq %r15, %rdx          # rdx = current write pointer for zeroing

	# Calculate number of 4-long chunks (32-byte AVX stores)
	movq %r13, %rax
	shrq $2, %rax            # rax = nbins / 4
	movq %rax, %rbx          # rbx = loop count for zeroing
	movq %r13, %rax
	andq $3, %rax            # rax = nbins % 4 (remainder)

	# Zero out ymm0
	vxorps %ymm0, %ymm0, %ymm0

	# Loop to zero out chunks of 4 longs (32 bytes each)
	cmpq $0, %rbx
	je 1f
2:
	vmovdqu %ymm0, (%rdx)
	addq $32, %rdx
	decq %rbx
	jnz 2b
1:

	# Zero out remaining elements (0 to 3 longs)
	cmpq $0, %rax
	je 3f
	movq $0, (%rdx)
	addq $8, %rdx
	decq %rax
	jle 3f
	movq $0, (%rdx)
	addq $8, %rdx
	decq %rax
	jle 3f
	movq $0, (%rdx)
	addq $8, %rdx
3:

	# ============================================
	# Phase 2: Histogram update
	# ============================================

	# r15 = hist base (preserved)
	# r14 = data pointer (start)
	# r12 = n

	movq %r14, %rsi      # rsi = current data pointer
	movq %r12, %rax      # rax = n (count)
	shrq $2, %rax        # rax = n / 4
	movq %rax, %rbx      # rbx = loop count for unrolled body
	movq %r12, %rax
	andq $3, %rax        # rax = n % 4 (tail)

	cmpq $0, %rbx
	je 4f

5:
	# Load 4 data values into temp registers
	movq  (%rsi), %rdi
	movq 8(%rsi), %rcx
	movq 16(%rsi), %r8
	movq 24(%rsi), %r9

	# Update hist[rdi], hist[rcx], hist[r8], hist[r9]
	# Use r10 as temporary for loading/incrementing bin values
	# Must use q (quadword) suffix for 64-bit operations on r10

	movq (%r15,%rdi,8), %r10
	addq $1, %r10
	movq %r10, (%r15,%rdi,8)

	movq (%r15,%rcx,8), %r10
	addq $1, %r10
	movq %r10, (%r15,%rcx,8)

	movq (%r15,%r8,8), %r10
	addq $1, %r10
	movq %r10, (%r15,%r8,8)

	movq (%r15,%r9,8), %r10
	addq $1, %r10
	movq %r10, (%r15,%r9,8)

	addq $32, %rsi       # advance data pointer by 4*8 = 32
	decq %rbx
	jnz 5b
4:

	# Tail: process remaining 0-3 elements
	cmpq $0, %rax
	je 6f
	movq (%rsi), %rdi
	movq (%r15,%rdi,8), %r10
	addq $1, %r10
	movq %r10, (%r15,%rdi,8)
	addq $8, %rsi
	decq %rax
	jle 6f
	movq (%rsi), %rdi
	movq (%r15,%rdi,8), %r10
	addq $1, %r10
	movq %r10, (%r15,%rdi,8)
	addq $8, %rsi
	decq %rax
	jle 6f
	movq (%rsi), %rdi
	movq (%r15,%rdi,8), %r10
	addq $1, %r10
	movq %r10, (%r15,%rdi,8)
6:

	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size histogram, .-histogram
