	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbp

	movq %rdi, %r8          # r8 = n
	movq %rsi, %r9          # r9 = data
	movq %rdx, %r10         # r10 = nbins
	movq %rcx, %r15         # r15 = hist

	# 1. Zero the histogram
	xorq %rax, %rax
	vpxor %ymm0, %ymm0, %ymm0
	movq %r15, %rdi
	movq %r10, %rcx
	shrq $3, %rcx
	jz .Lzero_remainder

	movq %rcx, %rdx
.Lzero_vec:
	vmovdqu %ymm0, (%rdi)
	vmovdqu %ymm0, 32(%rdi)
	addq $64, %rdi
	decq %rdx
	jnz .Lzero_vec

	shlq $6, %rcx
	addq %rcx, %rdi
	movq %r10, %rcx
	andq $7, %rcx
.Lzero_remainder:
	testq %rcx, %rcx
	jz .Lzero_done
	movq %rcx, %rdx
	xorq %rax, %rax
.Lzero_loop:
	movq %rax, (%rdi)
	addq $8, %rdi
	decq %rdx
	jnz .Lzero_loop
.Lzero_done:

	# 2. Count histogram
	movq %r8, %rcx
	movq %r9, %rdi
	testq %rcx, %rcx
	jz .Lcount_done

.Lcount_loop:
	movq (%rdi), %rax
	incl (%r15, %rax, 8)
	addq $8, %rdi
	decq %rcx
	jnz .Lcount_loop

.Lcount_done:

	popq %rbp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	vzeroupper
	ret

	.size	histogram, .-histogram
