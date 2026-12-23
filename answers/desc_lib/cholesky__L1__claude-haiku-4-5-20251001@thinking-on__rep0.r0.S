.globl cholesky
cholesky:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	mov %rdi, %r12          # r12 = n
	mov %rsi, %r13          # r13 = A
	xor %r14, %r14          # r14 = j (column counter)
	
.col_loop:
	cmp %r14, %r12
	jge .return_0_restore
	
	# d = A[j][j]
	mov %r14, %rax
	imul %r12, %rax         # rax = j*n
	add %r14, %rax          # rax = j*n + j
	movsd (%r13, %rax, 8), %xmm0
	
	# Subtract sum of A[j][k]^2 for k = 0 to j-1
	xor %rbx, %rbx          # rbx = k
	xorpd %xmm1, %xmm1     # xmm1 = sum
	
.sum_squares_loop:
	cmp %rbx, %r14
	jge .sum_squares_done
	
	mov %r14, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13, %rax, 8), %xmm2
	
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	
	inc %rbx
	jmp .sum_squares_loop
	
.sum_squares_done:
	subsd %xmm1, %xmm0
	
	# Check if d > 0
	xorpd %xmm2, %xmm2
	comisd %xmm2, %xmm0
	jbe .not_positive
	
	# A[j][j] = sqrt(d)
	sqrtsd %xmm0, %xmm0
	mov %r14, %rax
	imul %r12, %rax
	add %r14, %rax
	movsd %xmm0, (%r13, %rax, 8)
	
	# For each row i from j+1 to n-1
	mov %r14, %r15
	inc %r15
	
.row_loop:
	cmp %r15, %r12
	jge .col_loop_next
	
	# Load A[i][j]
	mov %r15, %rax
	imul %r12, %rax
	add %r14, %rax
	movsd (%r13, %rax, 8), %xmm0
	
	# Subtract sum of A[i][k] * A[j][k] for k = 0 to j-1
	xor %rbx, %rbx
	xorpd %xmm1, %xmm1
	
.sum_products_loop:
	cmp %rbx, %r14
	jge .sum_products_done
	
	mov %r15, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13, %rax, 8), %xmm2
	
	mov %r14, %rax
	imul %r12, %rax
	add %rbx, %rax
	movsd (%r13, %rax, 8), %xmm3
	
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	
	inc %rbx
	jmp .sum_products_loop
	
.sum_products_done:
	subsd %xmm1, %xmm0
	
	# Get A[j][j] and divide
	mov %r14, %rax
	imul %r12, %rax
	add %r14, %rax
	movsd (%r13, %rax, 8), %xmm2
	
	divsd %xmm2, %xmm0
	
	# Store A[i][j]
	mov %r15, %rax
	imul %r12, %rax
	add %r14, %rax
	movsd %xmm0, (%r13, %rax, 8)
	
	inc %r15
	jmp .row_loop
	
.col_loop_next:
	inc %r14
	jmp .col_loop
	
.not_positive:
	mov %r14, %rax
	inc %rax
	jmp .restore_and_return
	
.return_0_restore:
	xor %rax, %rax
	
.restore_and_return:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
