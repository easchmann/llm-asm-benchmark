	.text
	.globl spmv
	.type spmv, @function

spmv:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# 7th argument (y) is at 64(%rsp) after 7 pushes
	movq 64(%rsp), %r15
	movq %rdi, %r10              # nrows
	movq %rdx, %r11              # rowptr
	movq %rcx, %r12              # col
	movq %r8,  %r13              # val
	movq %r9,  %r14              # x

	xorq %rbx, %rbx              # i = 0

.Louter:
	cmpq %r10, %rbx
	je   .Ldone

	movq (%r11,%rbx,8), %rdx     # start = rowptr[i]
	movq 8(%r11,%rbx,8), %rcx    # end   = rowptr[i+1]

	pxor %xmm0, %xmm0            # s = 0.0

	cmpq %rcx, %rdx
	je   .Lstore_y               # empty row → y[i] = 0

.Linner:
	# Try to handle two elements at a time
	leaq 1(%rdx), %rax
	cmpq %rcx, %rax
	jae  .Linner_tail

	# Load column indices
	movq (%r12,%rdx,8), %rax      # col[k]
	movq 8(%r12,%rdx,8), %r8     # col[k+1]

	# Load values
	movsd (%r13,%rdx,8), %xmm1    # val[k]
	movsd 8(%r13,%rdx,8), %xmm2   # val[k+1]

	# Gather x values
	movsd (%r14,%rax,8), %xmm3    # x[col[k]]
	movsd (%r14,%r8,8), %xmm4     # x[col[k+1]]

	# Multiply and accumulate
	mulsd %xmm3, %xmm1
	mulsd %xmm4, %xmm2
	addsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	addq $2, %rdx
	jmp  .Linner

.Linner_tail:
	cmpq %rcx, %rdx
	je   .Lstore_y
	movq  (%r12,%rdx,8), %rax
	movsd (%r13,%rdx,8), %xmm1
	movsd (%r14,%rax,8), %xmm3
	mulsd %xmm3, %xmm1
	addsd %xmm1, %xmm0

.Lstore_y:
	movsd %xmm0, (%r15,%rbx,8)   # y[i] = s
	incq  %rbx
	jmp   .Louter

.Ldone:
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
