	.globl sort8
	.text
	.type sort8, @function

sort8:
	# void sort8(long n, long *a)
	# System V ABI: n in %rdi, a in %rsi
	# Callee-saved registers: rbx, rbp, r12-r15

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rcx		# rcx = n
	movq	%rsi, %r8		# r8 = a (base pointer)

	# Number of blocks = n / 8
	shrq	$3, %rcx		# rcx = n/8

	testq	%rcx, %rcx
	jz	.Ldone

	movq	$0, %r9		# r9 = block index

.Lloop:
	# Current 8-element block at a + r9*64
	movq	%r9, %rax
	salq	$6, %rax		# rax = r9 * 64
	leaq	(%r8, %rax), %rax		# rax = &a[r9*8]

	# Load 8 long values into registers
	# We use: r10=a[0], r11=a[1], r12=a[2], r13=a[3],
	#         r14=a[4], r15=a[5], rbx=a[6], rbp=a[7]
	movq	0*(%rax), %r10		# r10 = a[0]
	movq	8*(%rax), %r11		# r11 = a[1]
	movq	16*(%rax), %r12		# r12 = a[2]
	movq	24*(%rax), %r13		# r13 = a[3]
	movq	32*(%rax), %r14		# r14 = a[4]
	movq	40*(%rax), %r15		# r15 = a[5]
	movq	48*(%rax), %rbx		# rbx = a[6]
	movq	56*(%rax), %rbp		# rbp = a[7]

	# Sorting network for 8 elements
	# Mapping: 
	#   pos0=r10, pos1=r11, pos2=r12, pos3=r13,
	#   pos4=r14, pos5=r15, pos6=rbx,  pos7=rbp
	#
	# Comparators (i,j): compare positions i and j, swap if out of order
	#
	# Layer 1: (0,1), (2,3), (4,5), (6,7)
	# Layer 2: (0,2), (1,3), (4,6), (5,7)
	# Layer 3: (0,4), (1,5), (2,6), (3,7)
	# Layer 4: (1,4), (3,6)
	# Layer 5: (2,5), (3,7)
	# Layer 6: (2,4), (3,5)
	# Layer 7: (2,4)

	# Layer 1: (0,1): r10, r11
	cmpq	%r11, %r10
	jbe	.Lc1_0
	xchgq	%r10, %r11
.Lc1_0:
	# (2,3): r12, r13
	cmpq	%r13, %r12
	jbe	.Lc1_1
	xchgq	%r12, %r13
.Lc1_1:
	# (4,5): r14, r15
	cmpq	%r15, %r14
	jbe	.Lc1_2
	xchgq	%r14, %r15
.Lc1_2:
	# (6,7): rbx, rbp
	cmpq	%rbp, %rbx
	jbe	.Lc1_3
	xchgq	%rbx, %rbp
.Lc1_3:

	# Layer 2: (0,2): r10, r12
	cmpq	%r12, %r10
	jbe	.Lc2_0
	xchgq	%r10, %r12
.Lc2_0:
	# (1,3): r11, r13
	cmpq	%r13, %r11
	jbe	.Lc2_1
	xchgq	%r11, %r13
.Lc2_1:
	# (4,6): r14, rbx
	cmpq	%rbx, %r14
	jbe	.Lc2_2
	xchgq	%r14, %rbx
.Lc2_2:
	# (5,7): r15, rbp
	cmpq	%rbp, %r15
	jbe	.Lc2_3
	xchgq	%r15, %rbp
.Lc2_3:

	# Layer 3: (0,4): r10, r14
	cmpq	%r14, %r10
	jbe	.Lc3_0
	xchgq	%r10, %r14
.Lc3_0:
	# (1,5): r11, r15
	cmpq	%r15, %r11
	jbe	.Lc3_1
	xchgq	%r11, %r15
.Lc3_1:
	# (2,6): r12, rbx
	cmpq	%rbx, %r12
	jbe	.Lc3_2
	xchgq	%r12, %rbx
.Lc3_2:
	# (3,7): r13, rbp
	cmpq	%rbp, %r13
	jbe	.Lc3_3
	xchgq	%r13, %rbp
.Lc3_3:

	# Layer 4: (1,4): r11, r14
	cmpq	%r14, %r11
	jbe	.Lc4_0
	xchgq	%r11, %r14
.Lc4_0:
	# (3,6): r13, rbx
	cmpq	%rbx, %r13
	jbe	.Lc4_1
	xchgq	%r13, %rbx
.Lc4_1:

	# Layer 5: (2,5): r12, r15
	cmpq	%r15, %r12
	jbe	.Lc5_0
	xchgq	%r12, %r15
.Lc5_0:
	# (3,7): r13, rbp
	cmpq	%rbp, %r13
	jbe	.Lc5_1
	xchgq	%r13, %rbp
.Lc5_1:

	# Layer 6: (2,4): r12, r14
	cmpq	%r14, %r12
	jbe	.Lc6_0
	xchgq	%r12, %r14
.Lc6_0:
	# (3,5): r13, r15
	cmpq	%r15, %r13
	jbe	.Lc6_1
	xchgq	%r13, %r15
.Lc6_1:

	# Layer 7: (2,4): r12, r14
	cmpq	%r14, %r12
	jbe	.Lc7_0
	xchgq	%r12, %r14
.Lc7_0:

	# Store back to memory
	# Position 0: r10, Position 1: r11, Position 2: r12, Position 3: r13
	# Position 4: r14, Position 5: r15, Position 6: rbx,  Position 7: rbp
	movq	%r10,	0*(%rax)
	movq	%r11,	8*(%rax)
	movq	%r12,	16*(%rax)
	movq	%r13,	24*(%rax)
	movq	%r14,	32*(%rax)
	movq	%r15,	40*(%rax)
	movq	%rbx,	48*(%rax)
	movq	%rbp,	56*(%rax)

	# Increment block index
	incq	%r9
	decq	%rcx
	jnz	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size sort8, .-sort8
