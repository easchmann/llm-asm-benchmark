	.globl lower_bound
	.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Use vmovdqu for AVX
	# For each key, binary search in sorted.

	movq	%rdx, %r15          # q
	xorl	%r12d, %r12d        # i = 0

.Lloop_keys:
	cmpq	%r15, %r12
	jge	.Ldone

	movq	(%rcx,%r12,8), %r13 # key = keys[i]
	movq	%rdi, %r14          # hi = n
	xorl	%ebx, %ebx          # lo = 0

.Lbinary_search:
	cmpq	%r14, %rbx
	jge	.Lfound

	# mid = lo + (hi - lo) / 2   (avoid overflow)
	movq	%r14, %rax
	subq	%rbx, %rax
	shrq	$1, %rax
	addq	%rbx, %rax          # rax = mid

	movq	(%rsi,%rax,8), %rdx # sorted[mid]
	cmpq	%r13, %rdx
	jge	.Lgo_left

	# sorted[mid] < key -> lo = mid + 1
	leaq	1(%rax), %rbx
	jmp	.Lbinary_search

.Lgo_left:
	# sorted[mid] >= key -> hi = mid
	movq	%rax, %r14
	jmp	.Lbinary_search

.Lfound:
	movq	%rbx, (%r8,%r12,8)  # idx[i] = lo
	incq	%r12
	jmp	.Lloop_keys

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
