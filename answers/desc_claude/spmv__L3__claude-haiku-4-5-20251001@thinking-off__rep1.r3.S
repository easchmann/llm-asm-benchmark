.globl spmv

spmv:
	push %rbp
	mov %rsp, %rbp
	
	# Get y pointer from stack (7th argument)
	mov 16(%rbp), %r10
	
	# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
	# r8 = val, r9 = x, r10 = y
	
	test %rdi, %rdi
	jle .end
	
	xor %r11, %r11		# row counter
	
.row_loop:
	cmp %r11, %rdi
	jge .end
	
	# Get rowptr[row] and rowptr[row+1]
	mov (%rdx, %r11, 8), %r12	# rowptr[row]
	mov 8(%rdx, %r11, 8), %r13	# rowptr[row+1]
	
	# Initialize accumulator
	pxor %xmm0, %xmm0
	
	# Skip empty rows
	cmp %r12, %r13
	jle .store_result
	
.nnz_loop:
	cmp %r12, %r13
	jge .store_result
	
	mov (%rcx, %r12, 8), %r14	# col[nnz_idx]
	movsd (%r8, %r12, 8), %xmm1	# val[nnz_idx]
	movsd (%r9, %r14, 8), %xmm2	# x[col_idx]
	
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	
	inc %r12
	jmp .nnz_loop
	
.store_result:
	movsd %xmm0, (%r10, %r11, 8)
	inc %r11
	jmp .row_loop
	
.end:
	pop %rbp
	ret
