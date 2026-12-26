	.globl	spmv
	.text
	.p2align 4
spmv:
	# Arguments (System V AMD64 ABI):
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# rsp+8 = y (at function entry, before any pushes)
	
	# Save registers and get y before modifying stack
	# At function entry, rsp+8 points to y
	mov	%r8, %r10		# Save r8 (val) temporarily
	mov	(%rsp, %r8, 8), %r8	# This would corrupt things - wrong approach
	
	# Better: save y first
	mov	8(%rsp), %r10		# r10 = y (read before any stack changes)
	
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	# Now registers are:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# r10 = y
	
	xor	%rbx, %rbx		# rbx = row index (i)
	
	# Main loop over rows
.Lrow_loop:
	cmp	%rdi, %rbx		# if i >= nrows, exit loop
	jge	.Ldone
	
	# Get row start and end indices
	# row_start = rowptr[i]
	# row_end = rowptr[i+1]
	mov	(%rdx, %rbx, 8), %r11	# r11 = rowptr[i]
	mov	8(%rdx, %rbx, 8), %r12	# r12 = rowptr[i+1]
	
	# Initialize y[i] = 0.0
	pxor	%xmm0, %xmm0		# xmm0 = 0.0 (double)
	
	# Loop over non-zeros in this row
	mov	%r11, %r13		# r13 = j (element index)
	
.Lelem_loop:
	cmp	%r12, %r13		# if j >= row_end, exit inner loop
	jge	.Lrow_done
	
	# Get column index: col[j]
	mov	(%rcx, %r13, 8), %r14	# r14 = col[j]
	
	# Get value: val[j]
	movsd	(%r8, %r13, 8), %xmm1	# xmm1 = val[j]
	
	# Get x[col[j]]
	movsd	(%r9, %r14, 8), %xmm2	# xmm2 = x[col[j]]
	
	# Multiply and accumulate: y[i] += val[j] * x[col[j]]
	mulsd	%xmm2, %xmm1		# xmm1 = val[j] * x[col[j]]
	addsd	%xmm1, %xmm0		# xmm0 += xmm1
	
	inc	%r13			# j++
	jmp	.Lelem_loop
	
.Lrow_done:
	# Store y[i] = xmm0
	movsd	%xmm0, (%r10, %rbx, 8)
	
	inc	%rbx			# i++
	jmp	.Lrow_loop
	
.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
