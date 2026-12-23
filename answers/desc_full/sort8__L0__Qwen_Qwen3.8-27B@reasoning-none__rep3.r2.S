	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# System V: rdi = n, rsi = a
	# n is a positive multiple of 8
	# We process 8 elements at a time using the given sorting network.
	
	# Save callee-saved registers we'll use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp

.Lsort8_loop:
	movq	%rsi, %rax
	# rax points to current block of 8 longs: v[0]..v[7]
	
	# Load 8 elements into GPRs
	# v[0]=rbx, v[1]=r12, v[2]=r13, v[3]=r14, v[4]=r15, v[5]=rbp, v[6]=rcx, v[7]=rdx
	movq	(%rax),	%rbx
	movq	8(%rax),	%r12
	movq	16(%rax),	%r13
	movq	24(%rax),	%r14
	movq	32(%rax),	%r15
	movq	40(%rax),	%rbp
	movq	48(%rax),	%rcx
	movq	56(%rax),	%rdx
	
	# Stage 0: (0,1) - compare v[0], v[1]
	cmpq	%r12, %rbx
	jg	.Ls0_swap
.Ls0_swap:
	xchgq	%rbx, %r12

	# Stage 1: (2,3) - compare v[2], v[3]
	cmpq	%r14, %r13
	jg	.Ls1_swap
.Ls1_swap:
	xchgq	%r13, %r14

	# Stage 2: (4,5) - compare v[4], v[5]
	cmpq	%rbp, %r15
	jg	.Ls2_swap
.Ls2_swap:
	xchgq	%r15, %rbp

	# Stage 3: (6,7) - compare v[6], v[7]
	cmpq	%rdx, %rcx
	jg	.Ls3_swap
.Ls3_swap:
	xchgq	%rcx, %rdx

	# Stage 4: (0,2) - compare v[0], v[2]
	cmpq	%r13, %rbx
	jg	.Ls4_swap
.Ls4_swap:
	xchgq	%rbx, %r13

	# Stage 5: (1,3) - compare v[1], v[3]
	cmpq	%r14, %r12
	jg	.Ls5_swap
.Ls5_swap:
	xchgq	%r12, %r14

	# Stage 6: (4,6) - compare v[4], v[6]
	cmpq	%rcx, %r15
	jg	.Ls6_swap
.Ls6_swap:
	xchgq	%r15, %rcx

	# Stage 7: (5,7) - compare v[5], v[7]
	cmpq	%rdx, %rbp
	jg	.Ls7_swap
.Ls7_swap:
	xchgq	%rbp, %rdx

	# Stage 8: (1,2) - compare v[1], v[2]
	cmpq	%r13, %r12
	jg	.Ls8_swap
.Ls8_swap:
	xchgq	%r12, %r13

	# Stage 9: (5,6) - compare v[5], v[6]
	cmpq	%rcx, %rbp
	jg	.Ls9_swap
.Ls9_swap:
	xchgq	%rbp, %rcx

	# Stage 10: (0,4) - compare v[0], v[4]
	cmpq	%r15, %rbx
	jg	.Ls10_swap
.Ls10_swap:
	xchgq	%rbx, %r15

	# Stage 11: (3,7) - compare v[3], v[7]
	cmpq	%rdx, %r14
	jg	.Ls11_swap
.Ls11_swap:
	xchgq	%r14, %rdx

	# Stage 12: (1,5) - compare v[1], v[5]
	cmpq	%rbp, %r12
	jg	.Ls12_swap
.Ls12_swap:
	xchgq	%r12, %rbp

	# Stage 13: (2,6) - compare v[2], v[6]
	cmpq	%rcx, %r13
	jg	.Ls13_swap
.Ls13_swap:
	xchgq	%r13, %rcx

	# Stage 14: (1,4) - compare v[1], v[4]
	cmpq	%r15, %r12
	jg	.Ls14_swap
.Ls14_swap:
	xchgq	%r12, %r15

	# Stage 15: (3,6) - compare v[3], v[6]
	cmpq	%rcx, %r14
	jg	.Ls15_swap
.Ls15_swap:
	xchgq	%r14, %rcx

	# Stage 16: (2,4) - compare v[2], v[4]
	cmpq	%r15, %r13
	jg	.Ls16_swap
.Ls16_swap:
	xchgq	%r13, %r15

	# Stage 17: (3,5) - compare v[3], v[5]
	cmpq	%rbp, %r14
	jg	.Ls17_swap
.Ls17_swap:
	xchgq	%r14, %rbp

	# Stage 18: (3,4) - compare v[3], v[4]
	cmpq	%r15, %r14
	jg	.Ls18_swap
.Ls18_swap:
	xchgq	%r14, %r15

	# Store back
	movq	%rbx,	(%rax)
	movq	%r12,	8(%rax)
	movq	%r13,	16(%rax)
	movq	%r14,	24(%rax)
	movq	%r15,	32(%rax)
	movq	%rbp,	40(%rax)
	movq	%rcx,	48(%rax)
	movq	%rdx,	56(%rax)
	
	# Advance to next block
	addq	$64, %rsi	# 8 * 8 bytes
	subq	$8, %rdi	# n -= 8
	cmpq	$0, %rdi
	jg	.Lsort8_loop
	
	# Restore callee-saved registers
	po
	popl	%rbp
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx

.Ldone_sort8:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
