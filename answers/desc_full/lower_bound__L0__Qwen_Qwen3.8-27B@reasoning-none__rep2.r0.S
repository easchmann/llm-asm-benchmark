	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# Arguments (System V AMD64 ABI):
	#   %rdi = n
	#   %rsi = sorted (const long *)
	#   %rdx = q
	#   %rcx = keys (const long *)
	#   %r8  = idx (long *)
	#
	# Loop variable:
	#   %r9 = t (0 .. q-1)

	movq	%rdi, %r11          # n
	movq	%rsi, %r12          # sorted
	movq	%rdx, %r13          # q
	movq	%rcx, %r14          # keys
	movq	%r8,  %r15          # idx

	movq	$0, %r9             # t = 0

.Louter_loop:
	cmpq	%r13, %r9           # t < q?
	jge	.Ldone

	# For keys[t], perform binary search on sorted[0..n)
	movq	(%r14, %r9, 8), %rax   # key = keys[t]

	movq	$0, %rbx             # lo = 0
	movq	%r11, %rcx           # hi = n

.Linner_loop:
	cmpq	%rcx, %rbx           # lo < hi?
	jge	.Linner_done

	# mid = lo + (hi - lo) / 2
	# mid = (lo + hi) >> 1  (since hi >= lo, hi-lo >= 0)
	movq	%rbx, %rdi
	addq	%rcx, %rdi           # lo + hi
	sarq	$1, %rdi            # mid = (lo+hi) >> 1

	# sorted[mid]
	movq	(%r12, %rdi, 8), %rsi   # sorted[mid]
	cmpq	%rax, %rsi            # sorted[mid] < key?
	jl	.Lgo_lo
	# else hi = mid
	movq	%rdi, %rcx
	jmp	.Linner_loop

.Lgo_lo:
	# lo = mid + 1
	leaq	1(%rdi), %rbx
	jmp	.Linner_loop

.Linner_done:
	# idx[t] = lo
	movq	%rbx, (%r15, %r9, 8)

	incq	%r9
	jmp	.Louter_loop

.Ldone:
	ret

	.size lower_bound, .-lower_bound
