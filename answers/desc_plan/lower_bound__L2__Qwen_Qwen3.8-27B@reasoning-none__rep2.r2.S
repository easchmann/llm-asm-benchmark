	.file	"lower_bound.s"
	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# Arguments (System V):
	#   rdi = n
	#   rsi = sorted
	#   rdx = q
	#   rcx = keys
	#   r8  = idx

	# Save callee-saved registers
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	# Move arguments to callee-saved registers
	movq	%rdi, %r11      # r11 = n
	movq	%rsi, %r12      # r12 = sorted
	movq	%rdx, %r13      # r13 = q (remaining)
	movq	%rcx, %r14      # r14 = keys pointer
	movq	%r8,  %r15      # r15 = idx pointer

	# If q == 0, just return
	cmpq	$0, %r13
	jle	.Ldone

.Lscalar_loop:
	cmpq	$0, %r13
	je	.Ldone

	# Load key
	movq	(%r14), %rax

	# Binary search for rax in sorted[0..n-1]
	movq	$0, %rbx              # low = 0
	movq	%r11, %rcx           # high = n
	.Lsearch:
	cmpq	%rcx, %rbx
	jge	.Lsearch_done
	leaq	(%rbx, %rcx), %rdx
	shrq	$1, %rdx             # mid = (low + high) / 2
	movq	(%r12, %rdx, 8), %r8 # val = sorted[mid]
	cmpq	%rax, %r8
	jl	.Lsearch_low
	# sorted[mid] >= key: high = mid
	movq	%rdx, %rcx
	jmp	.Lsearch
	.Lsearch_low:
	# sorted[mid] < key: low = mid + 1
	leaq	1(%rdx), %rbx
	jmp	.Lsearch
	.Lsearch_done:
	# Result is in rbx (low)

	# Store result
	movq	%rbx, (%r15)

	addq	$8, %r14
	addq	$8, %r15
	decq	%r13
	jmp	.Lscalar_loop

.Ldone:
	# Restore callee-saved registers
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
