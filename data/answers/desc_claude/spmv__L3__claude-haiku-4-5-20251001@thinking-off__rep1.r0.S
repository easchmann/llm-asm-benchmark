.globl spmv

spmv:
	# Arguments:
	# rdi: nrows
	# rsi: ncols
	# rdx: rowptr
	# rcx: col
	# r8: val
	# r9: x
	# [rsp+8]: y (on stack due to System V AMD64 ABI)
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Load y pointer from stack
	mov 48(%rbp), %r10
	
	# rdi = nrows
	# rsi = ncols (not used directly, but available)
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
	jle .end
	
	# Get rowptr[row] and rowptr[row+1]
	mov (%rdx, %r11, 8), %r12	# rowptr[row]
	mov 8(%rdx, %r11, 8), %r13	# rowptr[row+1]
	
	# Initialize y[row] = 0.0
	movsd $0.0, %xmm0
	cvtsi2sd %r11, %xmm1
	pxor %xmm0, %xmm0
	
	# Check if row is empty
	cmp %r12, %r13
	jle .store_result
	
	# r12 = current nonzero index
	# r13 = end of nonzeros for this row
	# xmm0 = accumulator (sum)
	
.nnz_loop:
	cmp %r12, %r13
	jle .store_result
	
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
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
