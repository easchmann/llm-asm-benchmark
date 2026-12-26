	.text
	.globl histogram
	.type histogram, @function

histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# arg1: rdi = n
	# arg2: rsi = data
	# arg3: rdx = nbins
	# arg4: rcx = hist

	pushq %rbp
	movq %rsp, %rbp

	# Save caller's saved registers we will clobber
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# r12 = n
	movq %rdi, %r12
	# r13 = data
	movq %rsi, %r13
	# r14 = nbins
	movq %rdx, %r14
	# r15 = hist
	movq %rcx, %r15

	# Zero-initialize hist array: hist[0..nbins-1] = 0
	# Use rep stosq to zero out nbins * 8 bytes
	movq %r15, %rdi      # destination = hist
	movq %r14, %rcx      # count = nbins (in qwords)
	xorl %eax, %eax
	rep stosq

	# Now process data: for i in 0..n-1, hist[data[i]]++
	# We'll use a simple loop. For performance, we could use
	# vectorization, but let's do a scalar loop first, then consider
	# unrolling.

	# rax = current index i
	# rsi = data pointer
	# rdx = hist pointer

	xorl %eax, %eax        # i = 0
	movq %r13, %rsi        # rsi = data
	movq %r15, %rdx        # rdx = hist

	# Check if n is 0 (shouldn't be per spec, but be safe)
	testq %r12, %r12
	jle .Ldone

	# Process in chunks for efficiency.
	# We'll do a simple loop with some unrolling.

	# For a clean implementation, let's process 4 at a time:
	movq $4, %rcx
	movq %r12, %rbx
	divq %rcx
	movq %rax, %rbx         # rbx = n / 4 (full groups)
	# Actually, let me reconsider. Let's just do a straightforward
	# unrolled loop by 4.

	# Let me use a cleaner approach:
	# rbx = i (current index)
	# We process 4 iterations at a time when possible.

	xorl %eax, %eax        # i = 0

.Lloop_4:
	cmpq $4, %r12
	jl .Ltail

	# Load 4 data values
	movq (%r13), %rax
	movq 8(%r13), %r8
	movq 16(%r13), %r9
	movq 24(%r13), %r10

	# Increment hist[rax], hist[r8], hist[r9], hist[r10]
	# hist is at r15, each element is 8 bytes
	# hist[rax] is at r15 + rax*8

	movq (%r15,%rax,8), %r11
	addq $1, %r11
	movq %r11, (%r15,%rax,8)

	movq (%r15,%r8,8), %r11
	addq $1, %r11
	movq %r11, (%r15,%r8,8)

	movq (%r15,%r9,8), %r11
	addq $1, %r11
	movq %r11, (%r15,%r9,8)

	movq (%r15,%r10,8), %r11
	addq $1, %r11
	movq %r11, (%r15,%r10,8)

	addq $32, %r13          # data pointer += 32 bytes (4 * 8)
	subq $4, %r12           # remaining count -= 4
	jmp .Lloop_4

.Ltail:
	testq %r12, %r12
	je .Ldone

.Ltail_loop:
	movq (%r13), %rax
	movq (%r15,%rax,8), %r11
	addq $1, %r11
	movq %r11, (%r15,%rax,8)
	addq $8, %r13
	decq %r12
	jnz .Ltail_loop

.Ldone:
	# Restore registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size histogram, .-histogram
