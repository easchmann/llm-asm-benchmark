# ---------------------------------------------------------------------------
# sort8.S — sort groups of eight signed 64-bit integers in ascending order.
#
# void sort8(long n, long *a)   (System V AMD64, GNU as, AT&T syntax)
#
# n is a positive multiple of 8; each group a[8g .. 8g+7] is sorted in place.
#
# Method:
#   For every 8 consecutive elements, load the 8 values into eight general
#   purpose registers (one register per position), run an unrolled
#   24-comparator bitonic sorting network (for 8 inputs), and store them back.
#
#   A comparator is implemented branchlessly:
#       tmp = p
#       cmp q, p            ; signed: flags of (p - q)
#       cmovg/l q, p        ; p' = other value if it must move to p
#       cmovg/l tmp, q      ; q' = tmp  (= old p)
#   Direction 0 (ascending comparator):  smaller value -> p, larger -> q.
#   Direction 1 (descending comparator): larger value -> p, smaller -> q.
#
#   Bitonic network (valid for any input, signed values):
#     - sort positions 0..3 ascending and 4..7 descending,
#     - then bitonic-merge all 8 ascending.
# ---------------------------------------------------------------------------

	.text
	.globl sort8
	.type sort8, @function

	.p2align 4

# CMPX rp, rq, d
#   Signed 64-bit compare-exchange between the values in %rp and %rq.
#   d = 0: ascending  — value(rp) ends up <= value(rq).
#   d = 1: descending — value(rp) ends up >= value(rq).
#   Scratch: %r9.
.macro CMPX rp, rq, d
	.if \d
	movq	\rp, %r9
	cmpq	\rq, \rp
	cmovl	\rq, \rp
	cmovl	%r9, \rq
	.else
	movq	\rp, %r9
	cmpq	\rq, \rp
	cmovg	\rq, \rp
	cmovg	%r9, \rq
	.endif
.endm

# Position k lives in register:
#   0:%rax  1:%rbx  2:%rbp  3:%r12  4:%r13  5:%r14  6:%r15  7:%r8
.macro SORTNET
	# bitonic sort of [0..3] ascending
	CMPX %rax, %rbx, 0
	CMPX %rbp, %r12, 1
	CMPX %rax, %rbp, 0
	CMPX %rbx, %r12, 0
	CMPX %rax, %rbx, 0
	CMPX %rbp, %r12, 0
	# bitonic sort of [4..7] descending
	CMPX %r13, %r14, 1
	CMPX %r15, %r8, 0
	CMPX %r13, %r15, 1
	CMPX %r14, %r8, 1
	CMPX %r13, %r14, 1
	CMPX %r15, %r8, 1
	# bitonic merge of all 8 ascending: first compare-exchange level
	CMPX %rax, %r13, 0
	CMPX %rbx, %r14, 0
	CMPX %rbp, %r15, 0
	CMPX %r12, %r8, 0
	# merge halves of size 4
	CMPX %rax, %rbp, 0
	CMPX %rbx, %r12, 0
	CMPX %r13, %r15, 0
	CMPX %r14, %r8, 0
	# merges of size 2
	CMPX %rax, %rbx, 0
	CMPX %rbp, %r12, 0
	CMPX %r13, %r14, 0
	CMPX %r15, %r8, 0
.endm

sort8:
	# %rdi = n (multiple of 8), %rsi = a
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	(%rsi, %rdi, 8), %rcx		# %rcx = a + 8*n bytes = one-past-end

.Lloop:
	movq	  0(%rsi), %rax
	movq	  8(%rsi), %rbx
	movq	 16(%rsi), %rbp
	movq	 24(%rsi), %r12
	movq	 32(%rsi), %r13
	movq	 40(%rsi), %r14
	movq	 48(%rsi), %r15
	movq	 56(%rsi), %r8

	SORTNET

	movq	%rax,   0(%rsi)
	movq	%rbx,   8(%rsi)
	movq	%rbp,  16(%rsi)
	movq	%r12,  24(%rsi)
	movq	%r13,  32(%rsi)
	movq	%r14,  40(%rsi)
	movq	%r15,  48(%rsi)
	movq	%r8,   56(%rsi)

	addq	$64, %rsi			# next group (8 longs = 64 bytes)
	cmpq	%rcx, %rsi
	jb	.Lloop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size sort8, .-sort8
