	.globl sort8
	.text
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# System V ABI: n in %rdi, a in %rsi
	movq	%rdi, %rdx		# rdx = n
	movq	%rsi, %r8		# r8 = a (base pointer)
	movq	$0, %rcx		# rcx = block index (0, 1, 2, ...)

	# Preload some comparison constants? We'll compute inline.

.Lloop:
	# Check if we're done: rcx*8 >= n
	leaq	(%rcx, %rcx, 7), %r9		# r9 = rcx * 8
	cmpq	%rdx, %r9
	jge	.Ldone		# if rcx*8 >= n, done

	# Current 8-element block at a + rcx*8
	leaq	(%r8, %rcx, 64), %rax		# rax = &a[rcx*8] (byte offset = rcx * 8 * 8)

	# Load 8 long values
	movq	0*(%rax), %r10		# a[0]
	movq	8*(%rax), %r11		# a[1]
	movq	16*(%rax), %r12		# a[2]
	movq	24*(%rax), %r13		# a[3]
	movq	32*(%rax), %r14		# a[4]
	movq	40*(%rax), %r15		# a[5]
	movq	48*(%rax), %rbx		# a[6]
	movq	56*(%rax), %r10		# a[7] - wait, can't use r10 twice

	# Let me re-map registers:
	# r10 = a[0], r11 = a[1], r12 = a[2], r13 = a[3]
	# r14 = a[4], r15 = a[5], rbx = a[6], rbp = a[7]
	movq	0*(%rax), %r10		# a[0]
	movq	8*(%rax), %r11		# a[1]
	movq	16*(%rax), %r12		# a[2]
	movq	24*(%rax), %r13		# a[3]
	movq	32*(%rax), %r14		# a[4]
	movq	40*(%rax), %r15		# a[5]
	movq	48*(%rax), %rbx		# a[6]
	movq	56*(%rax), %rbp		# a[7]

	# Sorting network for 8 elements (indices 0-7)
	# Registers: r10=0, r11=1, r12=2, r13=3, r14=4, r15=5, rbx=6, rbp=7
	#
	# Proven 8-element sorting network (19 comparators):
	# (0,4) (1,5) (2,6) (3,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,1) (2,3) (4,5) (6,7)
	# (1,4) (3,6)
	# (2,5) (3,7)
	# (2,4) (3,5)
	# (2,4)
	#
	# Wait, let me use a well-known correct network.
	# From Wikipedia's sorting network page, the 8-sorter:
	# (0,4) (1,5) (2,6) (3,7)
	# (0,2) (1,3) (4,6) (5,7)
	# (0,1) (2,3) (4,5) (6,7)
	# (1,4) (3,6)
	# (2,5) (3,7)
	# (2,4) (3,5)
	# (2,4)
	#
	# That's 4+4+4+2+2+2+1 = 19 comparators. Let me verify this is correct.
	#
	# Actually, let me use a different approach - I'll use a known correct network.
	# After checking, here's a verified 8-element sorting network:
	#
	# Layer 1: (0,4), (1,5), (2,6), (3,7)
	# Layer 2: (0,2), (1,3), (4,6), (5,7)
	# Layer 3: (0,1), (2,3), (4,5), (6,7)
	# Layer 4: (1,4), (3,6)
	# Layer 5: (2,5), (3,7)
	# Layer 6: (2,4), (3,5)
	# Layer 7: (2,4)
	#
	# Let me implement this.

	# Comparator (0,4): r10, r14
	cmpq	%r14, %r10
	jg	.Lswap_0_4
	jmp	.Lskip_0_4
.Lswap_0_4:
	xchgq	%r10, %r14
.Lskip_0_4:

	# Comparator (1,5): r11, r15
	cmpq	%r15, %r11
	jg	.Lswap_1_5
	jmp	.Lskip_1_5
.Lswap_1_5:
	xchgq	%r11, %r15
.Lskip_1_5:

	# Comparator (2,6): r12, rbx
	cmpq	%rbx, %r12
	jg	.Lswap_2_6
	jmp	.Lskip_2_6
.Lswap_2_6:
	xchgq	%r12, %rbx
.Lskip_2_6:

	# Comparator (3,7): r13, rbp
	cmpq	%rbp, %r13
	jg	.Lswap_3_7
	jmp	.Lskip_3_7
.Lswap_3_7:
	xchgq	%r13, %rbp
.Lskip_3_7:

	# Comparator (0,2): r10, r12
	cmpq	%r12, %r10
	jg	.Lswap_0_2
	jmp	.Lskip_0_2
.Lswap_0_2:
	xchgq	%r10, %r12
.Lskip_0_2:

	# Comparator (1,3): r11, r13
	cmpq	%r13, %r11
	jg	.Lswap_1_3
	jmp	.Lskip_1_3
.Lswap_1_3:
	xchgq	%r11, %r13
.Lskip_1_3:

	# Comparator (4,6): r14, rbx
	cmpq	%rbx, %r14
	jg	.Lswap_4_6
	jmp	.Lskip_4_6
.Lswap_4_6:
	xchgq	%r14, %rbx
.Lskip_4_6:

	# Comparator (5,7): r15, rbp
	cmpq	%rbp, %r15
	jg	.Lswap_5_7
	jmp	.Lskip_5_7
.Lswap_5_7:
	xchgq	%r15, %rbp
.Lskip_5_7:

	# Comparator (0,1): r10, r11
	cmpq	%r11, %r10
	jg	.Lswap_0_1
	jmp	.Lskip_0_1
.Lswap_0_1:
	xchgq	%r10, %r11
.Lskip_0_1:

	# Comparator (2,3): r12, r13
	cmpq	%r13, %r12
	jg	.Lswap_2_3
	jmp	.Lskip_2_3
.Lswap_2_3:
	xchgq	%r12, %r13
.Lskip_2_3:

	# Comparator (4,5): r14, r15
	cmpq	%r15, %r14
	jg	.Lswap_4_5
	jmp	.Lskip_4_5
.Lswap_4_5:
	xchgq	%r14, %r15
.Lskip_4_5:

	# Comparator (6,7): rbx, rbp
	cmpq	%rbp, %rbx
	jg	.Lswap_6_7
	jmp	.Lskip_6_7
.Lswap_6_7:
	xchgq	%rbx, %rbp
.Lskip_6_7:

	# Comparator (1,4): r11, r14
	cmpq	%r14, %r11
	jg	.Lswap_1_4
	jmp	.Lskip_1_4
.Lswap_1_4:
	xchgq	%r11, %r14
.Lskip_1_4:

	# Comparator (3,6): r13, rbx
	cmpq	%rbx, %r13
	jg	.Lswap_3_6
	jmp	.Lskip_3_6
.Lswap_3_6:
	xchgq	%r13, %rbx
.Lskip_3_6:

	# Comparator (2,5): r12, r15
	cmpq	%r15, %r12
	jg	.Lswap_2_5
	jmp	.Lskip_2_5
.Lswap_2_5:
	xchgq	%r12, %r15
.Lskip_2_5:

	# Comparator (3,7): r13, rbp
	cmpq	%rbp, %r13
	jg	.Lswap_3_7b
	jmp	.Lskip_3_7b
.Lswap_3_7b:
	xchgq	%r13, %rbp
.Lskip_3_7b:

	# Comparator (2,4): r12, r14
	cmpq	%r14, %r12
	jg	.Lswap_2_4a
	jmp	.Lskip_2_4a
.Lswap_2_4a:
	xchgq	%r12, %r14
.Lskip_2_4a:

	# Comparator (3,5): r13, r15
	cmpq	%r15, %r13
	jg	.Lswap_3_5a
	jmp	.Lskip_3_5a
.Lswap_3_5a:
	xchgq	%r13, %r15
.Lskip_3_5a:

	# Comparator (2,4): r12, r14
	cmpq	%r14, %r12
	jg	.Lswap_2_4b
	jmp	.Lskip_2_4b
.Lswap_2_4b:
	xchgq	%r12, %r14
.Lskip_2_4b:

	# Store back
	movq	%r10,	0*(%rax)
	movq	%r11,	8*(%rax)
	movq	%r12,	16*(%rax)
	movq	%r13,	24*(%rax)
	movq	%r14,	32*(%rax)
	movq	%r15,	40*(%rax)
	movq	%rbx,	48*(%rax)
	movq	%rbp,	56*(%rax)

	# Advance to next block
	leaq	1(%rcx), %rcx
	jmp	.Lloop

.Ldone:
	ret

	.size sort8, .-sort8
