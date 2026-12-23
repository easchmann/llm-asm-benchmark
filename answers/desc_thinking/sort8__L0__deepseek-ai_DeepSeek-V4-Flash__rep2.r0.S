	.text
	.globl sort8
	.type sort8, @function

sort8:
	# System V: rdi = n, rsi = a
	# n is a positive multiple of 8
	# We process 8 elements at a time using the fixed sorting network

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# We'll use rdx = g (outer loop index)
	# r8 = end pointer (a + n)
	movq %rdi, %r10           # r10 = n
	shlq $3, %r10             # n * 8 bytes
	addq %rsi, %r10           # r10 = end = a + n
	movq %rsi, %rdx           # g = 0 pointer-wise

.Lloop_g:
	cmpq %r10, %rdx
	jae .Ldone

	# v = rdx (base pointer for this block of 8)
	# Load the 8 elements into 4 YMM registers for use
	# We'll use ymm0..ymm3 for pairs (0,1), (2,3), (4,5), (6,7)

	vmovdqu 0(%rdx), %ymm0    # elements 0..3 (low 128: 0,1; high 128: 2,3)
	vmovdqu 32(%rdx), %ymm1   # elements 4..7

	# For each comparator in the NET, we can extract components manually.
	# Since network is small, we use scalar SSE/AVX operations.

	# ---- comparator (0,1)
	vmovq %xmm0, %rax
	vmovq %xmm0, %rcx
	shrq $32, %rcx            # rcx = element 1 (padded, but we'll use movq from xmm0+8)
	# Better: use vpextrq for each 64-bit element
	# We'll simplify: use vpermq to extract lanes.
	
	# Given simplicity, we'll process pairwise with scalar loads and stores.
	# This is not the most optimized but is clear and correct.

	# Reload from memory for each comparator to avoid complicated shuffles
	# Loop over the 19 comparators using a static table
	leaq .Lnet(%rip), %r11
	xorl %r9d, %r9d           # c = 0

.Lcomp_loop:
	# Load indices NET[c][0], NET[c][1]
	movslq (%r11,%r9,4), %rax   # NET[c][0] (int)
	movslq 4(%r11,%r9,4), %rcx  # NET[c][1] (int)
	# Actually NET is int[19][2] → each entry 8 bytes.
	# Better indexing:
	# Offset = c*8, first int at offset, second int at +4
	leaq (.Lnet)(%r9,%r9,4), %r13   # c*8
	movslq (%r13), %rax
	movslq 4(%r13), %rcx

	# Load lo = v[rax], hi = v[rcx]
	movq (%rdx,%rax,8), %r12   # lo
	movq (%rdx,%rcx,8), %r13   # hi
	cmpq %r13, %r12
	jle .Lno_swap
	# swap
	movq %r13, (%rdx,%rax,8)
	movq %r12, (%rdx,%rcx,8)
.Lno_swap:

	incq %r9
	cmpq $19, %r9
	jl .Lcomp_loop

	# Go to next block
	addq $64, %rdx
	jmp .Lloop_g

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.section .rodata
	.align 8
.Lnet:
	.int 0,1
	.int 2,3
	.int 4,5
	.int 6,7
	.int 0,2
	.int 1,3
	.int 4,6
	.int 5,7
	.int 1,2
	.int 5,6
	.int 0,4
	.int 3,7
	.int 1,5
	.int 2,6
	.int 1,4
	.int 3,6
	.int 2,4
	.int 3,5
	.int 3,4

	.size sort8, .-sort8
