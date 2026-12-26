# spmv -- sparse matrix (CSR) times dense vector
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 args:
#   %rdi = nrows
#   %rsi = ncols            (not needed)
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   48(%rsp) = y  (7th argument on the stack)

	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Save callee-saved registers we use.
	# After 5 pushes: return address at 40(%rsp), so y (7th arg) is at 48(%rsp).
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rcx, %rbx              # %rbx = col base pointer
	mov %r8,  %r12              # %r12 = val base pointer
	mov 48(%rsp), %r13          # %r13 = y output pointer (advances 8 bytes per row)
	mov %rdx, %rsi              # %rsi = rowptr cursor (points at rowptr[i])
	# %rdi = rows remaining, %r9 = x pointer (kept fixed as base for indexing)

.Lrow_loop:
	mov (%rsi), %rax            # %rax = rowptr[i]   (start index of row i)
	mov 8(%rsi), %r10           # %r10 = rowptr[i+1] (end index of row i)
	sub %rax, %r10              # %r10 = number of nonzeros in row i
	lea (%rbx,%rax,8), %r14     # %r14 = &col[rowptr[i]]
	lea (%r12,%rax,8), %r15     # %r15 = &val[rowptr[i]]

	vxorpd %xmm1, %xmm1, %xmm1  # accumulator = 0

	test %r10, %r10
	je .Lstore                  # empty row: y[i] = 0

.Linner:
	mov (%r14), %rdx            # %rdx = col[k] (column index)
	add $8, %r14
	vmovsd (%r15), %xmm0        # %xmm0 = val[k]
	add $8, %r15
	vmulsd (%r9,%rdx,8), %xmm0, %xmm0   # %xmm0 = val[k] * x[col[k]]
	vaddsd %xmm0, %xmm1, %xmm1  # accumulate
	dec %r10
	jne .Linner

.Lstore:
	vmovsd %xmm1, (%r13)        # y[i] = row sum
	add $8, %r13
	add $8, %rsi                # advance rowptr cursor
	dec %rdi
	jne .Lrow_loop

	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size spmv, .-spmv
