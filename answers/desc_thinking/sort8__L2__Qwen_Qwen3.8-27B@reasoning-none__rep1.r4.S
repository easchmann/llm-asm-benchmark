	.globl sort8
	.text
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# System V ABI: n in %rdi, a in %rsi
	# Callee-saved registers: rbx, rbp, r12-r15

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rdx		# rdx = n
	movq	%rsi, %r8		# r8 = a (base pointer)
	movq	$0, %rcx		# rcx = block index (0, 1, 2, ...)

.Lloop:
	# Check if we're done: rcx*8 >= n
	# rcx*8 = rcx << 3
	movq	%rcx, %rax
	salq	$3, %rax
	cmpq	%rdx, %rax
	jge	.Ldone		# if rcx*8 >= n, done

	# Current 8-element block at a + rcx*8*8 = a + rcx*64
	# rcx*64 = rcx << 6
	salq	$3, %rax		# rax = rcx * 64
	leaq	(%r8, %rax), %rax		# rax = &a[rcx*8] (byte offset)

	# Load 8 long values into available registers
	# We use: r9=0, r10=1, r11=2, r12=3, r13=4, r14=5, r15=6, rbx=7
	movq	0*(%rax), %r9		# r9 = a[0]
	movq	8*(%rax), %r10		# r10 = a[1]
	movq	16*(%rax), %r11		# r11 = a[2]
	movq	24*(%rax), %r12		# r12 = a[3]
	movq	32*(%rax), %r13		# r13 = a[4]
	movq	40*(%rax), %r14		# r14 = a[5]
	movq	48*(%rax), %r15		# r15 = a[6]
	movq	56*(%rax), %rbx		# rbx = a[7]

	# Sorting network for 8 elements (19 comparators)
	# Layer 1: (0,4), (1,5), (2,6), (3,7)
	# Layer 2: (0,2), (1,3), (4,6), (5,7)
	# Layer 3: (0,1), (2,3), (4,5), (6,7)
	# Layer 4: (1,4), (3,6)
	# Layer 5: (2,5), (3,7)
	# Layer 6: (2,4), (3,5)
	# Layer 7: (2,4)

	# Comparator (0,4): r9, r13
	cmpq	%r13, %r9
	jg	.Lswap_0_4
	jmp	.Lskip_0_4
.Lswap_0_4:
	xchgq	%r9, %r13
.Lskip_0_4:

	# Comparator (1,5): r10, r14
	cmpq	%r14, %r10
	jg	.Lswap_1_5
	jmp	.Lskip_1_5
.Lswap_1_5:
	xchgq	%r10, %r14
.Lskip_1_5:

	# Comparator (2,6): r11, r15
	cmpq	%r15, %r11
	jg	.Lswap_2_6
	jmp	.Lskip_2_6
.Lswap_2_6:
	xchgq	%r11, %r15
.Lskip_2_6:

	# Comparator (3,7): r12, rbx
	cmpq	%rbx, %r12
	jg	.Lswap_3_7
	jmp	.Lskip_3_7
.Lswap_3_7:
	xchgq	%r12, %rbx
.Lskip_3_7:

	# Comparator (0,2): r9, r11
	cmpq	%r11, %r9
	jg	.Lswap_0_2
	jmp	.Lskip_0_2
.Lswap_0_2:
	xchgq	%r9, %r11
.Lskip_0_2:

	# Comparator (1,3): r10, r12
	cmpq	%r12, %r10
	jg	.Lswap_1_3
	jmp	.Lskip_1_3
.Lswap_1_3:
	xchgq	%r10, %r12
.Lskip_1_3:

	# Comparator (4,6): r13, r15
	cmpq	%r15, %r13
	jg	.Lswap_4_6
	jmp	.Lskip_4_6
.Lswap_4_6:
	xchgq	%r13, %r15
.Lskip_4_6:

	# Comparator (5,7): r14, rbx
	cmpq	%rbx, %r14
	jg	.Lswap_5_7
	jmp	.Lskip_5_7
.Lswap_5_7:
	xchgq	%r14, %rbx
.Lskip_5_7:

	# Comparator (0,1): r9, r10
	cmpq	%r10, %r9
	jg	.Lswap_0_1
	jmp	.Lskip_0_1
.Lswap_0_1:
	xchgq	%r9, %r10
.Lskip_0_1:

	# Comparator (2,3): r11, r12
	cmpq	%r12, %r11
	jg	.Lswap_2_3
	jmp	.Lskip_2_3
.Lswap_2_3:
	xchgq	%r11, %r12
.Lskip_2_3:

	# Comparator (4,5): r13, r14
	cmpq	%r14, %r13
	jg	.Lswap_4_5
	jmp	.Lskip_4_5
.Lswap_4_5:
	xchgq	%r13, %r14
.Lskip_4_5:

	# Comparator (6,7): r15, rbx
	cmpq	%rbx, %r15
	jg	.Lswap_6_7
	jmp	.Lskip_6_7
.Lswap_6_7:
	xchgq	%r15, %rbx
.Lskip_6_7:

	# Comparator (1,4): r10, r13
	cmpq	%r13, %r10
	jg	.Lswap_1_4
	jmp	.Lskip_1_4
.Lswap_1_4:
	xchgq	%r10, %r13
.Lskip_1_4:

	# Comparator (3,6): r12, r15
	cmpq	%r15, %r12
	jg	.Lswap_3_6
	jmp	.Lskip_3_6
.Lswap_3_6:
	xchgq	%r12, %r15
.Lskip_3_6:

	# Comparator (2,5): r11, r14
	cmpq	%r14, %r11
	jg	.Lswap_2_5
	jmp	.Lskip_2_5
.Lswap_2_5:
	xchgq	%r11, %r14
.Lskip_2_5:

	# Comparator (3,7): r12, rbx
	cmpq	%rbx, %r12
	jg	.Lswap_3_7b
	jmp	.Lskip_3_7b
.Lswap_3_7b:
	xchgq	%r12, %rbx
.Lskip_3_7b:

	# Comparator (2,4): r11, r13
	cmpq	%r13, %r11
	jg	.Lswap_2_4a
	jmp	.Lskip_2_4a
.Lswap_2_4a:
	xchgq	%r11, %r13
.Lskip_2_4a:

	# Comparator (3,5): r12, r14
	cmpq	%r14, %r12
	jg	.Lswap_3_5a
	jmp	.Lskip_3_5a
.Lswap_3_5a:
	xchgq	%r12, %r14
.Lskip_3_5a:

	# Comparator (2,4): r11, r13
	cmpq	%r13, %r11
	jg	.Lswap_2_4b
	jmp	.Lskip_2_4b
.Lswap_2_4b:
	xchgq	%r11, %r13
.Lskip_2_4b:

	# After sorting, the values are in:
	# Position 0: r9
	# Position 1: r10
	# Position 2: r11
	# Position 3: r12
	# Position 4: r13
	# Position 5: r14
	# Position 6: r15
	# Position 7: rbx

	# Store back. We need the base address again.
	# Recompute: r8 + rcx*64
	movq	%rcx, %rax
	salq	$6, %rax
	leaq	(%r8, %rax), %rax

	movq	%r9,	0*(%rax)
	movq	%r10,	8*(%rax)
	movq	%r11,	16*(%rax)
	movq	%r12,	24*(%rax)
	movq	%r13,	32*(%rax)
	movq	%r14,	40*(%rax)
	movq	%r15,	48*(%rax)
	movq	%rbx,	56*(%rax)

	# Increment block index
	incq	%rcx
	jmp	.Lloop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size sort8, .-sort8
