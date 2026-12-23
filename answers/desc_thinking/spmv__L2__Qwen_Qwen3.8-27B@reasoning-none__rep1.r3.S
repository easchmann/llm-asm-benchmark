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
	# stack: y at 8(%rsp) before push, 16(%rsp) after push

	pushq %rbp
	movq %rsp, %rbp

	# After push, original stack pointer is at 8(%rsp)
	# y is at 8(%rsp) from original rsp, which is now 16(%rsp) from new rsp?
	# Wait: 
	# pushq %rbp  -> rsp = old_rsp - 8
	# movq %rsp, %rbp -> rbp = old_rsp - 8
	# The arguments are on the original stack:
	# original_rdi, original_rsi, original_rdx, original_rcx, original_r8, original_r9 in registers
	# 7th argument (y) is at original_rsp + 8
	# Since we did one push, original_rsp = current_rsp + 8
	# So y is at (current_rsp + 8) + 8 = current_rsp + 16
	movq 16(%rsp), %r11      # y pointer
	movq %rdi, %rbx          # nrows saved in rbx

	movq $0, %r13            # i = 0

.spmv_outer:
	cmpq %rbx, %r13
	jge .spmv_done

	# start = rowptr[i]
	movq (%rdx,%r13,8), %r14
	# end = rowptr[i+1]
	movq 8(%rdx,%r13,8), %r15

	# y[i] = 0.0
	xorps %xmm0, %xmm0
	movsd %xmm0, (%r11,%r13,8)

	movq %r14, %r16          # j = start

.spmv_inner:
	cmpq %r15, %r16
	jge .spmv_next_row

	# colidx = col[j]
	movq (%rcx,%r16,8), %r17
	# v = val[j]
	movsd (%r8,%r16,8), %xmm1
	# xi = x[colidx]
	movsd (%r9,%r17,8), %xmm2
	# y[i] += v * xi
	mulsd %xmm2, %xmm1
	addsd (%r11,%r13,8), %xmm1
	movsd %xmm1, (%r11,%r13,8)

	addq $1, %r16
	jmp .spmv_inner

.spmv_next_row:
	addq $1, %r13
	jmp .spmv_outer

.spmv_done:
	popq %rbp
	ret

	.size spmv, .-spmv
