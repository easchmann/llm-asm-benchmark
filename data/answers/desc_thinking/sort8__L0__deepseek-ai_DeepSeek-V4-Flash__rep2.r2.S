	.text
	.globl sort8
	.type sort8, @function

sort8:
	# System V: rdi = n, rsi = a
	# n is a positive multiple of 8

	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# rdx = current block pointer (g)
	# r10 = end pointer = a + n*8
	movq %rdi, %r10
	shlq $3, %r10
	addq %rsi, %r10
	movq %rsi, %rdx

.Lloop_g:
	cmpq %r10, %rdx
	jae .Ldone

	# Load 8 elements into ymm0 (elements 0-3) and ymm1 (elements 4-7)
	vmovdqu 0(%rdx), %ymm0
	vmovdqu 32(%rdx), %ymm1

	# We will process the 19 comparators using scalar loads/stores.
	# This is straightforward and correct.

	leaq .Lnet(%rip), %r11
	xorl %r9d, %r9d           # c = 0

.Lcomp_loop:
	# Compute offset = c * 8
	movq %r9, %rax
	shlq $3, %rax
	addq %r11, %rax           # points to NET[c][0]

	# Load indices
	movslq (%rax), %rbx       # NET[c][0]
	movslq 4(%rax), %rbp      # NET[c][1]

	# Load lo = v[NET[c][0]], hi = v[NET[c][1]]
	movq (%rdx,%rbx,8), %r12
	movq (%rdx,%rbp,8), %r13

	cmpq %r13, %r12
	jle .Lno_swap

	# Swap
	movq %r13, (%rdx,%rbx,8)
	movq %r12, (%rdx,%rbp,8)

.Lno_swap:
	incq %r9
	cmpq $19, %r9
	jl .Lcomp_loop

	# Next 8‑element block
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

	# Use a local label for end of function
.Lend:
	.size sort8, .Lend - sort8
