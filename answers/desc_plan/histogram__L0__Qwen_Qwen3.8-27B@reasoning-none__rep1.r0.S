# x86-64 Linux, System V ABI
# void histogram(long n, const long *data, long nbins, long *hist)
#
# Arguments on entry:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist
#
# Callee-saved registers we will clobber: %rbx, %r12, %r13, %r14, %r15

	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Map arguments to callee-saved registers
	movq %rdi, %r14        # r14 = n
	movq %rsi, %r12        # r12 = data
	movq %rdx, %r15        # r15 = nbins
	movq %rcx, %r13        # r13 = hist

	# ---------------------------------------------------------------
	# Zero out hist[0 .. nbins-1]
	# ---------------------------------------------------------------
	movq %r13, %rbx        # rbx = pointer for zeroing (starts at hist)
	movq %r15, %rax        # rax = remaining count to zero

	# Vectorized zeroing: 4 longs (32 bytes) per iteration
	cmpq $4, %rax
	jl  .zero_tail

.zero_vec_loop:
	vpxorq %ymm0, %ymm0, %ymm0
	vmovups %ymm0, (%rbx)
	addq $32, %rbx
	subq $4, %rax
	cmpq $4, %rax
	jge .zero_vec_loop

.zero_tail:
	# Scalar zeroing for remaining elements (0..3)
	testq %rax, %rax
	jle .zero_done

.zero_tail_loop:
	movq $0, (%rbx)
	addq $8, %rbx
	decq %rax
	testq %rax, %rax
	jne .zero_tail_loop

.zero_done:

	# ---------------------------------------------------------------
	# Histogram computation: for i in 0..n-1: hist[data[i]]++
	# ---------------------------------------------------------------
	movq $0, %rax            # rax = i (loop counter)
	cmpq %r14, %rax
	je  .hist_done

.hist_loop:
	movq (%r12, %rax, 8), %rcx    # rcx = data[i] (index into hist)
	movq (%r13, %rcx, 8), %rdx    # rdx = hist[index]
	incq %rdx
	movq %rdx, (%r13, %rcx, 8)    # hist[index]++
	incq %rax
	cmpq %r14, %rax
	jne .hist_loop

.hist_done:

	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx

	ret

	.size histogram, .-histogram
