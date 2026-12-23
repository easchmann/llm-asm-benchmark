# spmv: y = M*x, M in CSR format
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 args:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     (rsp+8) = y at entry

	.text
	.globl spmv
spmv:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	# y is the 7th argument: at 6 pushed regs (48 bytes) + return addr (8) = 56(%rsp)
	mov 56(%rsp), %r15		# r15 = y

	xor %r11, %r11			# r11 = row index i
	mov %rdi, %r10			# r10 = rows remaining

.Lloop_row:
	test %r10, %r10
	je .Ldone

	mov (%rdx,%r11,8), %rbx		# rbx = rowptr[i]     (start index)
	mov 8(%rdx,%r11,8), %r12	# r12 = rowptr[i+1]   (end index)

	vxorpd %xmm0, %xmm0, %xmm0	# accumulator = 0.0

	sub %rbx, %r12			# r12 = nnz in this row
	je .Lstore			# empty row -> y = 0

.Linner:
	mov (%rcx,%rbx,8), %rax		# rax = col[k] (column index)
	vmovsd (%r8,%rbx,8), %xmm1	# xmm1 = val[k]
	vmulsd (%r9,%rax,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
	vaddsd %xmm1, %xmm0, %xmm0	# acc += val[k] * x[col[k]]
	inc %rbx
	dec %r12
	jne .Linner

.Lstore:
	vmovsd %xmm0, (%r15)		# y[i] = acc
	addq $8, %r15			# advance y pointer
	inc %r11			# i++
	dec %r10
	jmp .Lloop_row

.Ldone:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.section .note.GNU-stack,"",@progbits
