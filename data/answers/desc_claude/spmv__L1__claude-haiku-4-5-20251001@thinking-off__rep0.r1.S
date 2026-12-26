.globl spmv
.p2align 4
spmv:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8 = val
	# r9 = x
	# rbp+16 = y (return address at rbp+8, previous rbp at rbp+0)
	
	mov 16(%rbp), %r10	# r10 = y
	
	test %rdi, %rdi
	jle .done
	
	xor %r11, %r11		# r11 = current row i
	
.row_loop:
	cmp %r11, %rdi
	jge .done
	
	# Get rowptr[i] and rowptr[i+1]
	mov (%rdx, %r11, 8), %r12	# r12 = rowptr[i]
	mov 8(%rdx, %r11, 8), %r13	# r13 = rowptr[i+1]
	
	# Initialize accumulator
	xorpd %xmm0, %xmm0		# sum = 0.0
	
	cmp %r12, %r13
	jge .row_done
	
	# Process elements in row i
	mov %r12, %r14			# r14 = k (current index)
	
.element_loop:
	cmp %r14, %r13
	jge .row_done
	
	# Get col[k] and val[k]
	mov (%rcx, %r14, 8), %r15	# r15 = col[k]
	movsd (%r8, %r14, 8), %xmm1	# xmm1 = val[k]
	
	# Get x[col[k]]
	movsd (%r9, %r15, 8), %xmm2	# xmm2 = x[col[k]]
	
	# Multiply and accumulate
	mulsd %xmm2, %xmm1		# xmm1 = val[k] * x[col[k]]
	addsd %xmm1, %xmm0		# sum += val[k] * x[col[k]]
	
	inc %r14
	jmp .element_loop
	
.row_done:
	# Store y[i] = sum
	movsd %xmm0, (%r10, %r11, 8)
	
	inc %r11
	jmp .row_loop
	
.done:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
