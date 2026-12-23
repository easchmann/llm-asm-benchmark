# ---------------------------------------------------------------------------
# spmv.s -- CSR sparse matrix-vector multiply: y = A * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Row i of the CSR matrix holds nonzeros at positions rowptr[i] ..
# rowptr[i+1]-1 of the col/val arrays; col holds column indices, val the
# values, and rows may be empty.  This computes
#
#     y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# for every row, accumulating in stored order so the result is bit-for-bit
# what the straightforward C loop produces; empty rows yield exactly 0.0.
# rowptr/col are long arrays, so every index register holds an ELEMENT
# index and the memory operands scale it by 8.

	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function

# System V AMD64 register assignment on entry:
#   %rdi = nrows          %rsi = ncols (not needed for CSR traversal)
#   %rdx = rowptr         %rcx = col
#   %r8  = val            %r9  = x
#   y is the 7th argument: it sits at 8(%rsp) at function entry (right
#   above the return address).  It is fetched as the very first
#   instruction, before anything touches the stack, and kept in %rsi.
spmv:
	mov	8(%rsp), %rsi		# %rsi = y output cursor (7th argument)

.Lrow_loop:				# %rdx -> &rowptr[i], %rdi = rows left
	mov	(%rdx), %r10		# %r10 = k = rowptr[i]   (first nonzero)
	mov	8(%rdx), %r11		# %r11 = e = rowptr[i+1] (end sentinel)
	add	$8, %rdx		# advance rowptr to the next row's entry

	xorpd	%xmm0, %xmm0		# acc = 0.0  (also correct for empty rows)

.Lk_loop:				# walk k = %r10 over this row's nonzeros
	cmp	%r11, %r10		# k >= e ?
	jae	.Lstore

	mov	(%rcx,%r10,8), %rax	# c = col[k]          (column index)
	movsd	(%r9,%rax,8), %xmm1	# t = x[c]
	mulsd	(%r8,%r10,8), %xmm1	# t = t * val[k]
	addsd	%xmm1, %xmm0		# acc += t
	add	$1, %r10		# ++k   (element index: advance by ONE)
	jmp	.Lk_loop

.Lstore:
	movsd	%xmm0, (%rsi)		# y[i] = acc
	add	$8, %rsi		# advance to next element of y
	dec	%rdi			# one more row done
	jne	.Lrow_loop
	ret
	.size	spmv, .-spmv
