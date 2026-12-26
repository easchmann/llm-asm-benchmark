	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx      # rbx = n
	movq	%rsi, %r12      # r12 = sorted
	movq	%rcx, %r14      # r14 = keys
	movq	%r8,  %r15      # r15 = idx
	movq	%rdx, %r13      # r13 = q

	xorq	%rax, %rax     # t = 0

.Louter:
	cmpq	%r13, %rax
	jge	.Ldone

	# load key = keys[t]
	leaq	(%r14, %rax, 8), %rsi
	movq	(%rsi), %rsi     # rsi = keys[t]

	# binary search: find first i in [0,n] such that sorted[i] >= key
	xorq	%rcx, %rcx       # lo = 0
	movq	%rbx, %rdx       # hi = n

.Lbs:
	cmpq	%rdx, %rcx
	jge	.Lbs_done

	# mid = lo + (hi - lo) / 2  (avoids overflow)
	movq	%rdx, %rdi
	subq	%rcx, %rdi       # rdi = hi - lo
	shr	$1, %rdi         # rdi = (hi - lo) / 2
	addq	%rcx, %rdi       # rdi = mid

	# compare sorted[mid] with key
	movq	(%r12, %rdi, 8), %r8
	cmpq	%rsi, %r8        # r8 - rsi = sorted[mid] - key
	jl	.Lbs_lo            # if sorted[mid] < key, go to .Lbs_lo
	# sorted[mid] >= key: hi = mid
	movq	%rdi, %rdx
	jmp	.Lbs

.Lbs_lo:
	# lo = mid + 1
	leaq	1(%rdi), %rcx
	jmp	.Lbs

.Lbs_done:
	# rcx = lo = result
	movq	%rcx, (%r15, %rax, 8)  # idx[t] = lo

	incl	%eax
	jmp	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size lower_bound, .-lower_bound
