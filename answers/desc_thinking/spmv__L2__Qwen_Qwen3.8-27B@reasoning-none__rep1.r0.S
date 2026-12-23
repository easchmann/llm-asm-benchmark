	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Arguments (System V AMD64 ABI):
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# stack: y at 8(%rsp) after we load it

	movq 8(%rsp), %r11        # y pointer
	movq %rdi, %rbx           # nrows saved in rbx
	movq %rsi, %r12           # ncols saved (not really needed for loop)

	movq $0, %r13             # i = 0

.spmv_outer:
	cmpq %rbx, %r13
	jge .spmv_done

	# start = rowptr[i]
	movq (%rdx,%r13,8), %r14
	# end = rowptr[i+1]
	movq 8(%rdx,%r13,8), %r15

	# y[i] = 0.0
	movq $0, %r16
	shrq $1, %r16             # r16 = 0 (we want 0.0 as a qword: all zeros)
	# Actually we need to store 0.0 as a double. 0.0 in memory is 8 zero bytes.
	movq $0, %r17
	movq %r17, (%r11,%r13,8)  # y[i] = 0.0

	movq %r14, %r18           # j = start

.spmv_inner:
	cmpq %r15, %r18
	jge .spmv_next_row

	# colidx = col[j]
	movq (%rcx,%r18,8), %r19
	# v = val[j]
	movsd (%r8,%r18,8), %xmm0
	# xi = x[colidx]
	movsd (%r9,%r19,8), %xmm1
	# y[i] += v * xi
	mulsd %xmm1, %xmm0
	addsd (%r11,%r13,8), %xmm0
	movsd %xmm0, (%r11,%r13,8)

	incl %r18
	jmp .spmv_inner

.spmv_next_row:
	incl %r13
	jmp .spmv_outer

.spmv_done:
	ret

	.size spmv, .-spmv
