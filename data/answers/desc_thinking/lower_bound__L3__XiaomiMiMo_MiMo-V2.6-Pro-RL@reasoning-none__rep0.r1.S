	.text
	.globl	lower_bound

lower_bound:
	# %rdi : long n
	# %rsi : const long *sorted
	# %rdx : long q
	# %rcx : const long *keys
	# %r8  : long *idx
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

.L_keys_loop:
	testq   %r14, %r14
	jz      .L_end

	# Read key
	movq   (%r15), %rax

	# Lower Bound Binary search
	movq   %r12, %rcx   # hi = n
	xorq   %rdx, %rdx   # lo = 0

.L_loop_binary:
	cmpq   %rcx, %rdx
	jae    .L_loop_done

	movq   %rdx, %rsi
	addq   %rcx, %rsi
	shrq   $1, %rsi     # mid = (lo + hi) >> 1

	movq   (%r13, %rsi, 8), %rbx
	cmpq   %rax, %rbx
	jge    .L_skip_left

	# if (sorted[mid] < key) lo = mid + 1
	leaq   1(%rsi), %rdx
	jmp    .L_loop_binary

.L_skip_left:
	# else hi = mid
	movq   %rsi, %rcx
	jmp    .L_loop_binary

.L_loop_done:
	# Result in %rdx (lo)
	movq   %rdx, (%r8)

	# Update pointers
	addq   $8, %r15
	addq   $8, %r8
	decq   %r14
	jmp    .L_keys_loop

.L_end:
	addq   $128, %rsp
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbp
	popq   %rbx
	ret
