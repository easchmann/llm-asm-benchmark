	.globl spmv
	.type spmv, @function

spmv:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# 6 pushes = 48 bytes; y (7th arg) is at original rsp+8 = current rsp+56
	movq 56(%rsp), %rbx          # rbx = y

	# %rdi = nrows, %rdx = rowptr, %rcx = col, %r8 = val, %r9 = x, %rbx = y

	xorl %r12d, %r12d            # i = 0

.Lrow_loop:
	cmpq %r12, %rdi
	je   .Ldone

	# load row boundaries
	movq  (%rdx, %r12, 8), %r13   # r13 = rowptr[i]   (start)
	movq  8(%rdx, %r12, 8), %r14  # r14 = rowptr[i+1] (end)

	cmpq %r13, %r14
	je   .Lstore_zero

	# accumulate dot product for this row
	xorps %xmm0, %xmm0           # sum = 0.0
	movq  %r13, %r15             # k = start

.Linner_loop:
	movq  (%rcx, %r15, 8), %r10  # r10 = col[k]
	movsd (%r9, %r10, 8), %xmm1  # xmm1 = x[col[k]]
	movsd (%r8, %r15, 8), %xmm2  # xmm2 = val[k]
	mulsd %xmm1, %xmm2           # xmm2 = val[k] * x[col[k]]
	addsd %xmm2, %xmm0           # sum  += val[k] * x[col[k]]
	incq  %r15
	cmpq  %r14, %r15
	jl    .Linner_loop

	movsd %xmm0, (%rbx, %r12, 8) # y[i] = sum
	incq  %r12
	jmp   .Lrow_loop

.Lstore_zero:
	xorps %xmm0, %xmm0
	movsd %xmm0, (%rbx, %r12, 8) # y[i] = 0.0
	incq  %r12
	jmp   .Lrow_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
