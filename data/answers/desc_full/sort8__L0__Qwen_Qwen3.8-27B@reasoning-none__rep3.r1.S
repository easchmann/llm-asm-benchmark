	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# System V: rdi = n, rsi = a
	# n is a positive multiple of 8
	# We process 8 elements at a time using the given sorting network.
	
	# Check if n == 0 (though problem says positive multiple of 8, handle edge case)
	cmpq	$0, %rdi
	jle	.Ldone_sort8

.Lsort8_loop:
	movq	%rsi, %rax
	# rax points to current block of 8 longs: v[0]..v[7]
	
	# Load 8 elements into GPRs
	# v[0]=rcx, v[1]=rdx, v[2]=r8, v[3]=r9, v[4]=r10, v[5]=r11, v[6]=r12, v[7]=r13
	movq	(%rax),	%rcx
	movq	8(%rax),	%rdx
	movq	16(%rax),	%r8
	movq	24(%rax),	%r9
	movq	32(%rax),	%r10
	movq	40(%rax),	%r11
	movq	48(%rax),	%r12
	movq	56(%rax),	%r13
	
	# Stage 0: (0,1) - compare v[0], v[1]
	cmpq	%rdx, %rcx
	jg	.Ls0_swap
.Ls0_swap:
	xchgq	%rcx, %rdx

	# Stage 1: (2,3) - compare v[2], v[3]
	cmpq	%r9, %r8
	jg	.Ls1_swap
.Ls1_swap:
	xchgq	%r8, %r9

	# Stage 2: (4,5) - compare v[4], v[5]
	cmpq	%r11, %r10
	jg	.Ls2_swap
.Ls2_swap:
	xchgq	%r10, %r11

	# Stage 3: (6,7) - compare v[6], v[7]
	cmpq	%r13, %r12
	jg	.Ls3_swap
.Ls3_swap:
	xchgq	%r12, %r13

	# Stage 4: (0,2) - compare v[0], v[2]
	cmpq	%r8, %rcx
	jg	.Ls4_swap
.Ls4_swap:
	xchgq	%rcx, %r8

	# Stage 5: (1,3) - compare v[1], v[3]
	cmpq	%r9, %rdx
	jg	.Ls5_swap
.Ls5_swap:
	xchgq	%rdx, %r9

	# Stage 6: (4,6) - compare v[4], v[6]
	cmpq	%r12, %r10
	jg	.Ls6_swap
.Ls6_swap:
	xchgq	%r10, %r12

	# Stage 7: (5,7) - compare v[5], v[7]
	cmpq	%r13, %r11
	jg	.Ls7_swap
.Ls7_swap:
	xchgq	%r11, %r13

	# Stage 8: (1,2) - compare v[1], v[2]
	cmpq	%r8, %rdx
	jg	.Ls8_swap
.Ls8_swap:
	xchgq	%rdx, %r8

	# Stage 9: (5,6) - compare v[5], v[6]
	cmpq	%r12, %r11
	jg	.Ls9_swap
.Ls9_swap:
	xchgq	%r11, %r12

	# Stage 10: (0,4) - compare v[0], v[4]
	cmpq	%r10, %rcx
	jg	.Ls10_swap
.Ls10_swap:
	xchgq	%rcx, %r10

	# Stage 11: (3,7) - compare v[3], v[7]
	cmpq	%r13, %r9
	jg	.Ls11_swap
.Ls11_swap:
	xchgq	%r9, %r13

	# Stage 12: (1,5) - compare v[1], v[5]
	cmpq	%r11, %rdx
	jg	.Ls12_swap
.Ls12_swap:
	xchgq	%rdx, %r11

	# Stage 13: (2,6) - compare v[2], v[6]
	cmpq	%r12, %r8
	jg	.Ls13_swap
.Ls13_swap:
	xchgq	%r8, %r12

	# Stage 14: (1,4) - compare v[1], v[4]
	cmpq	%r10, %rdx
	jg	.Ls14_swap
.Ls14_swap:
	xchgq	%rdx, %r10

	# Stage 15: (3,6) - compare v[3], v[6]
	cmpq	%r12, %r9
	jg	.Ls15_swap
.Ls15_swap:
	xchgq	%r9, %r12

	# Stage 16: (2,4) - compare v[2], v[4]
	cmpq	%r10, %r8
	jg	.Ls16_swap
.Ls16_swap:
	xchgq	%r8, %r10

	# Stage 17: (3,5) - compare v[3], v[5]
	cmpq	%r11, %r9
	jg	.Ls17_swap
.Ls17_swap:
	xchgq	%r9, %r11

	# Stage 18: (3,4) - compare v[3], v[4]
	cmpq	%r10, %r9
	jg	.Ls18_swap
.Ls18_swap:
	xchgq	%r9, %r10

	# Store back
	movq	%rcx,	(%rax)
	movq	%rdx,	8(%rax)
	movq	%r8,	16(%rax)
	movq	%r9,	24(%rax)
	movq	%r10,	32(%rax)
	movq	%r11,	40(%rax)
	movq	%r12,	48(%rax)
	movq	%r13,	56(%rax)
	
	# Advance to next block
	addq	$64, %rsi	# 8 * 8 bytes
	subq	$8, %rdi	# n -= 8
	cmpq	$0, %rdi
	jg	.Lsort8_loop
	
.Ldone_sort8:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
