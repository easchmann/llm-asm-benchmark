	.text
	.globl spmv
	.type spmv, @function

# System V x86-64 calling convention:
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# [rsp+8] = y  (7th argument, in memory)

spmv:
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	push	r10
	push	r11

	# Save arguments to named variables via registers
	mov	r10, rdi		# nrows
	mov	r11, rsi		# ncols
	mov	r12, rdx		# rowptr
	mov	r13, rcx		# col
	mov	r14, r8		# val
	mov	r15, r9		# x
	mov	rbx, [rbp+48]	# y pointer

	# r10 = nrows, r11 = ncols, r12 = rowptr, r13 = col, r14 = val, r15 = x
	# rbx = y

	mov	rax, r10		# row counter i
	jmp .loop_top

.loop_body:
	# Compute y[i]
	# start = rowptr[i], end = rowptr[i+1]
	mov	rax, [r12 + rax*8]		# start = rowptr[i]
	mov	rdx, [r12 + rax*8 + 8]		# end = rowptr[i+1]
	# start is in rax, end is in rdx
	# k goes from start to end-1
	mov	rcx, rax		# k = start
	vxorps xmm0, xmm0, xmm0		# sum = 0.0

	cmp	rcx, rdx
	je	.loop_skip

.inner_loop:
	# acc += val[k] * x[col[k]]
	mov	rsi, [r13 + rcx*8]		# col_idx = col[k]
	movsd xmm1, [r14 + rcx*8]		# v = val[k]
	mulsd xmm1, [r15 + rsi*8]		# v *= x[col[k]]
	addsd xmm0, xmm1			# sum += v
	inc	rcx
	cmp	rcx, rdx
	jl	.inner_loop

.loop_skip:
	# y[i] = sum
	movsd [rbx + rax*8], xmm0

	# Advance i
	inc	rax

.loop_top:
	cmp	rax, r10
	jl	.loop_body

	# Epilogue
	vzeroupper
	pop	r11
	pop	r10
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size spmv, .-spmv
