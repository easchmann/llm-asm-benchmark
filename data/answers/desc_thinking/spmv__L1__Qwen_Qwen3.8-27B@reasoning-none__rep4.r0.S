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

	# Save arguments to named variables via registers
	mov	r10, rdi		# nrows
	mov	r11, rsi		# ncols
	mov	r12, rdx		# rowptr
	mov	r13, rcx		# col
	mov	r14, r8		# val
	mov	r15, r9		# x
	mov	rax, [rbp+40]	# y pointer (7th arg, 8*5=40 bytes from old rsp... wait)
	# Actually with pushed registers, let's recompute.
	# Original stack: [rsp] = return address, [rsp+8] = y
	# After push rbp: [rsp]=rbp, [rsp+8]=ret, [rsp+16]=y
	# After push rbx: [rsp]=rbx, [rsp+8]=rbp, [rsp+16]=ret, [rsp+24]=y
	# After push r12: [rsp]=r12, [rsp+8]=rbx, [rsp+16]=rbp, [rsp+24]=ret, [rsp+32]=y
	# After push r13: [rsp]=r13, [rsp+8]=r12, [rsp+16]=rbx, [rsp+24]=rbp, [rsp+32]=ret, [rsp+40]=y
	# After push r14: [rsp]=r14, ... [rsp+48]=y
	# After push r15: [rsp]=r15, ... [rsp+56]=y
	# So y is at [rbp+40] where rbp points to saved rbp which is at [rsp+40]... 
	# Let me just save y earlier.

	# Let me redo the stack frame more carefully.
	# I'll restore and redo.

spmv_start:
	# We already pushed rbp, rbx, r12-r15. Let me just re-fetch y from the right place.
	# The function prologue was:
	#   push rbp
	#   mov rbp, rsp
	#   push rbx
	#   push r12
	#   push r13
	#   push r14
	#   push r15
	# So relative to rbp (which points to saved rbp):
	# [rbp]     = saved rbp
	# [rbp+8]   = return address
	# [rbp+16]  = y (7th arg)
	# [rbp+24]  = rbx
	# [rbp+32]  = r12
	# [rbp+40]  = r13
	# [rbp+48]  = r14
	# [rbp+56]  = r15

	mov	rax, [rbp+16]		# y pointer

	# r10 = nrows, r11 = ncols, r12 = rowptr, r13 = col, r14 = val, r15 = x
	# rax = y

	mov	rbx, r10		# row counter i
	jmp .loop_top

.loop_body:
	# Compute y[i]
	# start = rowptr[i], end = rowptr[i+1]
	mov	rax, [r12 + rbx*8]		# start = rowptr[i]
	mov	rdx, [r12 + rbx*8 + 8]		# end = rowptr[i+1]
	# start is in rax, end is in rdx
	# k goes from start to end-1
	mov	ecx, eax		# k = start
	vxorps xmm0, xmm0, xmm0		# sum = 0.0

	je	.loop_skip		# if start == end, jump over inner loop (but we need to check properly)
	# Actually, if start >= end, skip. Since start <= end always, we check if they're equal.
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
	movsd [rax + rbx*8], xmm0

	# Advance i
	inc	rbx

.loop_top:
	cmp	rbx, r10
	jl	.loop_body

	# Epilogue
	vzeroupper
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size spmv, .-spmv
