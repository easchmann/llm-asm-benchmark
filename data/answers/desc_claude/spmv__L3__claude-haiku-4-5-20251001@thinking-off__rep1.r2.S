.globl spmv

spmv:
	# Arguments (System V AMD64 ABI):
	# rdi: nrows
	# rsi: ncols
	# rdx: rowptr
	# rcx: col
	# r8: val
	# r9: x
	# [rsp+8]: y (7th argument on stack)
	
	# Save y pointer immediately before modifying stack
	mov 8(%rsp), %r10	# y pointer from stack
	
	push %rbp
	mov %rsp, %rbp
	sub $8, %rsp		# Align stack to 16 bytes if needed
	
	# Now we have:
	# rdi = nrows
	# rsi = ncols (not used)
	# rdx = rowptr
	# rcx = col
	# r8 = val
	# r9 = x
	# r10 = y
	
	# Check if nrows <= 0
	cmp $0, %rdi
	jle .end
	
	# r11 = current row index
	xor %r11, %r11
	
.row_loop:
	cmp %r11, %rdi
	jge .end
	
	# Get rowptr[row] and rowptr[row+1]
	mov (%rdx, %r11, 8), %r12	# rowptr[row]
	mov 8(%rdx, %r11, 8), %r13	# rowptr[row+1]
	
	# Initialize accumulator to 0.0
	pxor %xmm0, %xmm0
	
	# Check if row is empty
	cmp %r12, %r13
	jle .store_result
	
.nnz_loop:
	cmp %r12, %r13
	jge .store_result
	
	# Get column index
	mov (%rcx, %r12, 8), %r14	# col[nnz_idx]
	
	# Get value
	movsd (%r8, %r12, 8), %xmm1	# val[nnz_idx]
	
	# Get x[col[nnz_idx]]
	movsd (%r9, %r14, 8), %xmm2	# x[col_idx]
	
	# Multiply and accumulate
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	# Move to next nonzero
	inc %r12
	jmp .nnz_loop
	
.store_result:
	# Store y[row] = accumulator
	movsd %xmm0, (%r10, %r11, 8)
	
	# Move to next row
	inc %r11
	jmp .row_loop
	
.end:
	add $8, %rsp
	pop %rbp
	ret
