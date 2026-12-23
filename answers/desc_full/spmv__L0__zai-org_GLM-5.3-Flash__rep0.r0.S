# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] (after entry) = y
#
# Computes y[i] = sum_k val[k] * x[col[k]] for k in rowptr[i] .. rowptr[i+1]-1

	.text
	.globl spmv
spmv:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp

	# After 6 pushes (48 bytes), return address is at 48(%rsp), y at 56(%rsp).
	mov	56(%rsp), %rbp		# y

	mov	%rdi, %r15		# r15 = nrows
	mov	%rdx, %r14		# r14 = rowptr
	mov	%rcx, %r13		# r13 = col
	mov	%r8,  %r12		# r12 = val
	mov	%r9,  %rbx		# rbx = x

	xor	%r10d, %r10d		# r10 = i = 0
.Lrow_loop:
	cmp	%r15, %r10
	jge	.Ldone

	# rax = rowptr[i]   (start index of row i)
	mov	(%r14,%r10,8), %rax
	# r11 = rowptr[i+1] (end index of row i)
	lea	1(%r10), %r11
	mov	(%r14,%r11,8), %r11

	pxor	%xmm0, %xmm0		# xmm0 = s = 0.0
	jmp	.Lcheck

.Lk_loop:
	mov	(%r13,%rax,8), %rdx	# rdx = col[k]
	movsd	(%r12,%rax,8), %xmm1	# xmm1 = val[k]
	mulsd	(%rbx,%rdx,8), %xmm1	# xmm1 = val[k] * x[col[k]]
	addsd	%xmm1, %xmm0		# s += ...
	inc	%rax

.Lcheck:
	cmp	%r11, %rax
	jl	.Lk_loop

	# y[i] = s
	movsd	%xmm0, (%rbp,%r10,8)

	inc	%r10
	jmp	.Lrow_loop

.Ldone:
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
