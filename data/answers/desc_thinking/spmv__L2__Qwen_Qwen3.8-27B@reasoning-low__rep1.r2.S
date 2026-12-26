	.text
	.globl spmv
	.type spmv, @function

spmv:
	movq  8(%rsp), %r10            # y (7th argument, on stack)
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r11
	movq  %rdi, %r12              # nrows
	movq  %rdx, %r13              # rowptr
	movq  %rcx, %r14              # col
	movq  %r8,  %r15              # val
	movq  %r9,  %rbx              # x
	# %r10 = y
	xorl  %eax, %eax              # i = 0

.Louter:
	cmpq  %r12, %rax
	jge   .Ldone
	movq  (%r13,%rax,8), %rcx     # j = rowptr[i]
	movq  8(%r13,%rax,8), %rdx    # end = rowptr[i+1]
	xorpd %xmm0, %xmm0            # acc = 0.0

.Linner:
	cmpq  %rdx, %rcx
	jge   .Lstore
	movq  (%r14,%rcx,8), %r11     # col[j]
	movsd (%rbx,%r11,8), %xmm1    # x[col[j]]
	movsd (%r15,%rcx,8), %xmm2    # val[j]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	addq  $1, %rcx
	jmp   .Linner

.Lstore:
	movsd %xmm0, (%r10,%rax,8)
	addq  $1, %rax
	jmp   .Louter

.Ldone:
	popq  %r11
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	ret
	.size spmv, .-spmv
