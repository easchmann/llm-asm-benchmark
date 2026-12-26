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
	movq (%r15), %rax   # no, we need to offset by group*64
	# base = r15 + r12 * 64
	leaq 0(%r15,%r12,64), %rax
	
	# Load 8 longs into temp array on stack
	movq  0(%rax),  0(%rsp)
	movq  8(%rax),  8(%rsp)
	movq 16(%rax), 16(%rsp)
	movq 24(%rax), 24(%rsp)
	movq 32(%rax), 32(%rsp)
	movq 40(%rax), 40(%rsp)
	movq 48(%rax), 48(%rsp)
	movq 56(%rax), 56(%rsp)
	
	# Insertion sort on 0(%rsp) through 56(%rsp)
	# i from 1 to 7
	movq $1, %rcx     # i
.cmp_i $7, .ins_end  # we'll use a manual loop
.ins_loop:
	# key = arr[i]
	movq 0(%rsp,%rcx,8), %r8   # key
	movq %rcx, %r9
	decq %r9                 # j = i-1
.ins_inner:
	cmpq $-1, %r9
	jle .ins_place
	movq 0(%rsp,%r9,8), %r10   # arr[j]
	cmpq %r8, %r10            # compare key with arr[j]
	jle .ins_place             # if key >= arr[j], place
	# arr[j+1] = arr[j]
	movq %r10, 8(%rsp,%r9,8)
	decq %r9
	jmp .ins_inner
.ins_place:
	movq %r8, 8(%rsp,%r9,8)
	incq %rcx
	cmpq $7, %rcx
	jle .ins_loop
.ins_end:
	
	# Store back
	movq  0(%rsp),  0(%rax)
	movq  8(%rsp),  8(%rax)
	movq 16(%rsp), 16(%rax)
	movq 24(%rsp), 24(%rax)
	movq 32(%rsp), 32(%rax)
	movq 40(%rsp), 40(%rax)
	movq 48(%rsp), 48(%rax)
	movq 56(%rsp), 56(%rax)
	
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
