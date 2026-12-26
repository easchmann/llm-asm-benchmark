	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# System V calling convention:
	# rdi = n
	# rsi = a
	# rdx = out
	# 
	# void prefix_sum(long n, const long *a, long *out)
	# long s = 0;
	# for (long i = 0; i < n; i++) {
	#     s += a[i];
	#     out[i] = s;
	# }

	# We'll use a simple loop. For performance, we could unroll,
	# but let's keep it clear and correct first.

	pushq %rbp
	movq %rsp, %rbp

	# Save callee-saved registers we'll use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12  # n
	movq %rsi, %r13  # a
	movq %rdx, %r14  # out

	movq $0, %rax    # s = 0
	movq $0, %rcx    # i = 0

	.align 16
.Lloop:
	cmpq %r12, %rcx
	jge .Ldone

	movq (%r13, %rcx, 8), %r8   # a[i]
	addq %r8, %rax               # s += a[i]
	movq %rax, (%r14, %rcx, 8)  # out[i] = s
	incq %rcx
	jmp .Lloop

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp

	ret

	.size prefix_sum, .-prefix_sum
