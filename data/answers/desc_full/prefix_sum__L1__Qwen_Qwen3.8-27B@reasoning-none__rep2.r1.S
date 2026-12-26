	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# System V x86-64 calling convention:
	# rdi = n
	# rsi = a (const long *)
	# rdx = out (long *)
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	pushq %r10
	pushq %r9

	movq %rdi, %r15        # n
	movq %rsi, %r12        # a
	movq %rdx, %r13        # out

	# r14 will hold the running sum s
	movq $0, %r14          # s = 0

	# rbx = a pointer, r13 = out pointer
	movq %r12, %rbx        # rbx = a
	movq %r13, %r13        # r13 = out

	movq %r15, %rcx        # rcx = n
	andq $3, %rax          # rax = n % 4 (will be set below properly)
	# Actually, let's do it cleanly:
	movq %r15, %rax        # rax = n
	andq $3, %rax          # rax = n % 4
	movq %r15, %rcx        # rcx = n
	shrq $2, %rcx          # rcx = n / 4

	# Unroll by 4
.Lloop4:
	cmpq $0, %rcx
	jle .Lend4
	# Load 4 elements
	movq (%rbx), %r9
	movq 8(%rbx), %r10
	movq 16(%rbx), %r11
	movq 24(%rbx), %r8

	# Compute prefixes
	addq %r9, %r14         # s = s + a0
	movq %r14, (%r13)     # out[0] = s

	addq %r10, %r14       # s = s + a1
	movq %r14, 8(%r13)    # out[1] = s

	addq %r11, %r14       # s = s + a2
	movq %r14, 16(%r13)   # out[2] = s

	addq %r8, %r14        # s = s + a3
	movq %r14, 24(%r13)   # out[3] = s

	addq $32, %rbx
	addq $32, %r13
	decq %rcx
	jmp .Lloop4

.Lend4:
	# Handle remaining rax elements (0 to 3)
.Lrem_loop:
	cmpq $0, %rax
	jle .Ldone

	# Process one element
	movq (%rbx), %r8
	addq %r8, %r14
	movq %r14, (%r13)

	addq $8, %rbx
	addq $8, %r13
	decq %rax
	jmp .Lrem_loop

.Ldone:
	popq %r9
	popq %r10
	popq %r11
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size prefix_sum, .-prefix_sum
	.section .note.GNU-stack,"",@progbits
