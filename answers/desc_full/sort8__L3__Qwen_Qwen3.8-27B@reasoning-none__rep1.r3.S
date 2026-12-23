	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq %rbp
	movq %rsp, %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbx

	movq %rdi, %r14   # r14 = n
	movq %rsi, %r15   # r15 = a

	subq $64, %rsp     # 8 slots of 8 bytes for temp array

	movq %r14, %rbx
	shrq $3, %rbx     # rbx = n/8

	testq %rbx, %rbx
	jle .done

	movq $0, %r12     # group index

.group_loop:
	# base = r15 + r12 * 64
	movq %r12, %rax
	shlq $6, %rax     # rax = r12 * 64
	addq %r15, %rax   # rax = base address

	# Load 8 longs into temp array on stack
	movq  0(%rax),  -64(%rbp)
	movq  8(%rax),  -56(%rbp)
	movq 16(%rax),  -48(%rbp)
	movq 24(%rax),  -40(%rbp)
	movq 32(%rax),  -32(%rbp)
	movq 40(%rax),  -24(%rbp)
	movq 48(%rax),  -16(%rbp)
	movq 56(%rax),  -8(%rbp)

	# Insertion sort on the 8 elements in memory
	# i from 1 to 7
	movq $1, %rcx     # i
.ins_loop:
	# key = arr[i]
	movq -64(%rbp,%rcx,8), %r8   # key
	movq %rcx, %r9
	decq %r9                 # j = i-1
.ins_inner:
	cmpq $-1, %r9
	jle .ins_place
	movq -64(%rbp,%r9,8), %r10   # arr[j]
	cmpq %r8, %r10            # compare key with arr[j]
	jle .ins_place             # if key >= arr[j], place
	# arr[j+1] = arr[j]
	# j+1 offset = -64 + (j+1)*8 = -56 + j*8
	movq %r10, -56(%rbp,%r9,8)
	decq %r9
	jmp .ins_inner

.ins_place:
	# Put key at arr[j+1]
	# j+1 offset = -64 + (j+1)*8 = -56 + j*8
	movq %r8, -56(%rbp,%r9,8)

	incq %rcx
	cmpq $8, %rcx
	jl .ins_loop

	# Store back
	movq -64(%rbp),  0(%rax)
	movq -56(%rbp),  8(%rax)
	movq -48(%rbp), 16(%rax)
	movq -40(%rbp), 24(%rax)
	movq -32(%rbp), 32(%rax)
	movq -24(%rbp), 40(%rax)
	movq -16(%rbp), 48(%rax)
	movq  -8(%rbp), 56(%rax)

	incq %r12
	cmpq %r12, %rbx
	jl .group_loop

.done:
	addq $64, %rsp
	popl %rbx
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popq %rbp
	ret
	.size sort8, .-sort8
