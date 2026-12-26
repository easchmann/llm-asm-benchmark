	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# System V: rdi = n, rsi = a
	# n is a positive multiple of 8
	# We process 8 elements at a time using the given sorting network.
	
	# Check if n == 0 (though problem says positive multiple of 8, handle edge case)
	cmpq	%rdi, $0
	jle	.Ldone_sort8

.Lsort8_loop:
	movq	%rsi, %rax
	# rax points to current block of 8 longs: v[0]..v[7]
	# Load 8 values into registers
	# We'll use 8 general purpose registers for the 8 values
	# Actually, let's use SSE2/AVX to do min/max operations
	
	# Load 8 64-bit integers. We can load 4 at a time with mm/ xmm (128-bit = 2 longs)
	# Or use movaps with 256-bit for 4 longs, but we need 8.
	# Let's load using movq into registers, then use cmp/max/min instructions.
	
	# Alternative: use SSE2 to do pairwise comparisons.
	# Each 128-bit register holds 2 longs.
	
	# Load into XMM registers:
	# xmm0: v[0], v[1]
	# xmm1: v[2], v[3]
	# xmm2: v[4], v[5]
	# xmm3: v[6], v[7]
	
	# But sorting network operates on indices 0-7, so we need to be careful.
	# Let's just load each element into a GPR and do explicit comparisons.
	# That might be simpler but slower. With 19 stages, each doing compare + possible swap.
	
	# Actually, using SSE2 we can do min/max on pairs of 64-bit integers.
	# We have 4 xmm registers, each holding 2 longs.
	# We need to implement the 19-stage network.
	
	# Let me think about this differently. The network has specific index pairs.
	# We can track the values in 8 GPRs: r8-r15 (or use other registers).
	# On x86-64 System V, we need to preserve r12-r15, rbx, rbp. r8-r11 are caller-saved.
	
	# Let's use: rax=v[0], rcx=v[1], rdx=v[2], r8=v[3], r9=v[4], r10=v[5], r11=v[6], r12=v[7]
	# Wait, r12 is callee-saved, so we need to save/restore it. That's fine.
	
	# Actually, let me use a different approach. Load all 8 into xmm registers using SSE2
	# and use the min/max semantics. But the network doesn't just do adjacent swaps;
	# it does specific index pairs. So I need to map indices to specific halves of xmm regs.
	
	# Let me just use GPRs. Save callee-saved regs if needed.
	
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# Load 8 elements
	movq	(%rax),	%rcx	# v[0]
	movq	8(%rax),	%rdx	# v[1]
	movq	16(%rax),	%r8	# v[2]
	movq	24(%rax),	%r9	# v[3]
	movq	32(%rax),	%r10	# v[4]
	movq	40(%rax),	%r11	# v[5]
	movq	48(%rax),	%r12	# v[6]
	movq	56(%rax),	%r13	# v[7]
	
	# Now implement the 19-stage sorting network.
	# NET[0] = {0,1}: compare v[0], v[1]
	# We'll write a helper pattern for each stage.
	
	# Define a macro-like approach: for each pair (i,j), compare and swap if needed.
	
	# Stage 0: (0,1)
	cmpq	%rdx, %rcx
	jg	.Ls0
.Ls0_done:
	jmp	.Ls0_done
.Ls0:
	xchgq	%rcx, %rdx
.Ls0_done:
	
	# Stage 1: (2,3)
	cmpq	%r9, %r8
	jg	.Ls1
.Ls1_done:
	jmp	.Ls1_done
.Ls1:
	xchgq	%r8, %r9
.Ls1_done:
	
	# Stage 2: (4,5)
	cmpq	%r11, %r10
	jg	.Ls2
.Ls2_done:
	jmp	.Ls2_done
.Ls2:
	xchgq	%r10, %r11
.Ls2_done:
	
	# Stage 3: (6,7)
	cmpq	%r13, %r12
	jg	.Ls3
.Ls3_done:
	jmp	.Ls3_done
.Ls3:
	xchgq	%r12, %r13
.Ls3_done:
	
	# Stage 4: (0,2)
	cmpq	%r8, %rcx
	jg	.Ls4
.Ls4_done:
	jmp	.Ls4_done
.Ls4:
	xchgq	%rcx, %r8
.Ls4_done:
	
	# Stage 5: (1,3)
	cmpq	%r9, %rdx
	jg	.Ls5
.Ls5_done:
	jmp	.Ls5_done
.Ls5:
	xchgq	%rdx, %r9
.Ls5_done:
	
	# Stage 6: (4,6)
	cmpq	%r12, %r10
	jg	.Ls6
.Ls6_done:
	jmp	.Ls6_done
.Ls6:
	xchgq	%r10, %r12
.Ls6_done:
	
	# Stage 7: (5,7)
	cmpq	%r13, %r11
	jg	.Ls7
.Ls7_done:
	jmp	.Ls7_done
.Ls7:
	xchgq	%r11, %r13
.Ls7_done:
	
	# Stage 8: (1,2)
	cmpq	%r8, %rdx
	jg	.Ls8
.Ls8_done:
	jmp	.Ls8_done
.Ls8:
	xchgq	%rdx, %r8
.Ls8_done:
	
	# Stage 9: (5,6)
	cmpq	%r12, %r11
	jg	.Ls9
.Ls9_done:
	jmp	.Ls9_done
.Ls9:
	xchgq	%r11, %r12
.Ls9_done:
	
	# Stage 10: (0,4)
	cmpq	%r10, %rcx
	jg	.Ls10
.Ls10_done:
	jmp	.Ls10_done
.Ls10:
	xchgq	%rcx, %r10
.Ls10_done:
	
	# Stage 11: (3,7)
	cmpq	%r13, %r9
	jg	.Ls11
.Ls11_done:
	jmp	.Ls11_done
.Ls11:
	xchgq	%r9, %r13
.Ls11_done:
	
	# Stage 12: (1,5)
	cmpq	%r11, %rdx
	jg	.Ls12
.Ls12_done:
	jmp	.Ls12_done
.Ls12:
	xchgq	%rdx, %r11
.Ls12_done:
	
	# Stage 13: (2,6)
	cmpq	%r12, %r8
	jg	.Ls13
.Ls13_done:
	jmp	.Ls13_done
.Ls13:
	xchgq	%r8, %r12
.Ls13_done:
	
	# Stage 14: (1,4)
	cmpq	%r10, %rdx
	jg	.Ls14
.Ls14_done:
	jmp	.Ls14_done
.Ls14:
	xchgq	%rdx, %r10
.Ls14_done:
	
	# Stage 15: (3,6)
	cmpq	%r12, %r9
	jg	.Ls15
.Ls15_done:
	jmp	.Ls15_done
.Ls15:
	xchgq	%r9, %r12
.Ls15_done:
	
	# Stage 16: (2,4)
	cmpq	%r10, %r8
	jg	.Ls16
.Ls16_done:
	jmp	.Ls16_done
.Ls16:
	xchgq	%r8, %r10
.Ls16_done:
	
	# Stage 17: (3,5)
	cmpq	%r11, %r9
	jg	.Ls17
.Ls17_done:
	jmp	.Ls17_done
.Ls17:
	xchgq	%r9, %r11
.Ls17_done:
	
	# Stage 18: (3,4)
	cmpq	%r10, %r9
	jg	.Ls18
.Ls18_done:
	jmp	.Ls18_done
.Ls18:
	xchgq	%r9, %r10
.Ls18_done:
	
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
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	popl	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
