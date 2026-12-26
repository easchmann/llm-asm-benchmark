	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	# rdi = n, rsi = a

.Ltop:
	cmpq	$8, %rdi
	jl	.Ldone

	# Load 8 longs
	movq	0(%rsi), %r8
	movq	8(%rsi), %r9
	movq	16(%rsi), %r10
	movq	24(%rsi), %r11
	movq	32(%rsi), %r12
	movq	40(%rsi), %r13
	movq	48(%rsi), %r14
	movq	56(%rsi), %r15

	# Compare-exchange helper macro
	# cmp2 rA, rB: if rA > rB swap
	# Step 1: sort pairs (0,1),(2,3),(4,5),(6,7)
	cmpq	%r9, %r8
	jle	.L01
	xchg	%r8, %r9
.L01:
	cmpq	%r11, %r10
	jle	.L23
	xchg	%r10, %r11
.L23:
	cmpq	%r13, %r12
	jle	.L45
	xchg	%r12, %r13
.L45:
	cmpq	%r15, %r14
	jle	.L67
	xchg	%r14, %r15
.L67:

	# Step 2: (0,2),(1,3),(4,6),(5,7)
	cmpq	%r10, %r8
	jle	.L02
	xchg	%r8, %r10
.L02:
	cmpq	%r11, %r9
	jle	.L13
	xchg	%r9, %r11
.L13:
	cmpq	%r14, %r12
	jle	.L46
	xchg	%r12, %r14
.L46:
	cmpq	%r15, %r13
	jle	.L57
	xchg	%r13, %r15
.L57:

	# Step 3: (0,1),(2,3),(4,5),(6,7) again
	cmpq	%r9, %r8
	jle	.L01b
	xchg	%r8, %r9
.L01b:
	cmpq	%r11, %r10
	jle	.L23b
	xchg	%r10, %r11
.L23b:
	cmpq	%r13, %r12
	jle	.L45b
	xchg	%r12, %r13
.L45b:
	cmpq	%r15, %r14
	jle	.L67b
	xchg	%r14, %r15
.L67b:

	# Now: r8<=r9<=r10<=r11 (sorted low 4), r12<=r13<=r14<=r15 (sorted high 4)

	# Merge low: r8..r11 with high: r12..r15
	# We'll use registers: low in r8,r9,r10,r11; high in r12,r13,r14,r15
	# Output 8 sorted. Use rax, rbx, rbp as scratch for output.
	# Actually let's merge in-place using a standard merge.
	# Use: rax=li (index into low), rbx=hi (index into high), rbp=output count.
	# But better: let's do a straightforward merge into the stack, then store.

	subq	$64, %rsp
	movq	%r8, 0(%rsp)
	movq	%r9, 8(%rsp)
	movq	%r10, 16(%rsp)
	movq	%r11, 24(%rsp)
	movq	%r12, 32(%rsp)
	movq	%r13, 40(%rsp)
	movq	%r14, 48(%rsp)
	movq	%r15, 56(%rsp)

	# Insertion sort 8 elements on stack (simple, correct)
	movq	$1, %rcx
.Lins_outer:
	cmpq	$8, %rcx
	jge	.Lins_done
	movq	(%rsp,%rcx,8), %rdx
	movq	%rcx, %rax
.Lins_inner:
	cmpq	$0, %rax
	jle	.Lins_place
	movq	-8(%rsp,%rax,8), %rbx
	cmpq	%rdx, %rbx
	jle	.Lins_place
	movq	%rbx, (%rsp,%rax,8)
	subq	$1, %rax
	jmp	.Lins_inner
.Lins_place:
	movq	%rdx, (%rsp,%rax,8)
	addq	$1, %rcx
	jmp	.Lins_outer
.Lins_done:

	movq	0(%rsp), %rdx
	movq	%rdx, 0(%rsi)
	movq	8(%rsp), %rdx
	movq	%rdx, 8(%rsi)
	movq	16(%rsp), %rdx
	movq	%rdx, 16(%rsi)
	movq	24(%rsp), %rdx
	movq	%rdx, 24(%rsi)
	movq	32(%rsp), %rdx
	movq	%rdx, 32(%rsi)
	movq	40(%rsp), %rdx
	movq	%rdx, 40(%rsi)
	movq	48(%rsp), %rdx
	movq	%rdx, 48(%rsi)
	movq	56(%rsp), %rdx
	movq	%rdx, 56(%rsi)

	addq	$64, %rsp
	addq	$64, %rsi
	subq	$8, %rdi
	jmp	.Ltop

.Ldone:
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	sort8, .-sort8
