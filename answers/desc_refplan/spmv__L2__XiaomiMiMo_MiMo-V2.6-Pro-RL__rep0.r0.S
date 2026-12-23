	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	# Arguments (System V AMD64):
	#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
	#   y = seventh argument -> 8(%rsp) on entry (8-byte return address at (%rsp))
	movq	8(%rsp), %r10		# r10 = y pointer (advanced per row)

	testq	%rdi, %rdi		# nrows >= 1 is guaranteed, but be safe
	je	.Ldone

	# Register usage inside the loops:
	#   rdi = remaining rows, rdx -> rowptr[i], r10 -> y[i]
	#   rax = k (current nonzero index), rsi = end = rowptr[i+1]
	#   r11 = col[k] (column index), xmm0 = running row sum, xmm1 = temp
	#   rsi (ncols) is not needed afterwards.
.Lrow:
	movq	(%rdx), %rax		# k = rowptr[i]
	movq	8(%rdx), %rsi		# end = rowptr[i+1]   (rowptr has nrows+1 entries)
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0.0

	cmpq	%rsi, %rax		# empty row? -> store 0.0
	jge	.Lstore

	.p2align 4
.Lnz:
	movq	(%rcx,%rax,8), %r11	# j = col[k]
	vmovsd	(%r8,%rax,8), %xmm1	# xmm1 = val[k]
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1	# xmm1 = val[k] * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0	# sum += product (in order of k)
	incq	%rax			# k++
	cmpq	%rsi, %rax
	jl	.Lnz

.Lstore:
	vmovsd	%xmm0, (%r10)		# y[i] = sum
	addq	$8, %rdx		# advance rowptr pointer
	addq	$8, %r10		# advance y pointer
	decq	%rdi			# one row done
	jnz	.Lrow

.Ldone:
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
