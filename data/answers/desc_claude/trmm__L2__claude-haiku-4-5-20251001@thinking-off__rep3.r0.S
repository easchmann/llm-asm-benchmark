	.text
	.globl trmm
	.type trmm, @function
trmm:
	# Arguments:
	# rdi = m (number of rows/cols of A)
	# rsi = n (number of columns of B)
	# rdx = alpha (double)
	# rcx = A (pointer to m x m matrix, row-major)
	# r8 = B (pointer to m x n matrix, row-major)
	
	# We compute B = alpha * A^T * B
	# A is unit lower triangular (diagonal = 1, only strictly lower part used)
	# So A^T is unit upper triangular
	
	# Strategy:
	# Process column j of B from j=0 to n-1
	# For each column j of B:
	#   We need to compute: B_new[:, j] = alpha * A^T * B[:, j]
	#   Since A^T is unit upper triangular:
	#   B_new[i, j] = alpha * (B[i, j] + sum_{k=i+1}^{m-1} A[k, i] * B[k, j])
	
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Check if m or n is 0
	cmp $0, %rdi
	jle .done
	cmp $0, %rsi
	jle .done
	
	mov %rdi, %r12           # r12 = m
	mov %rsi, %r13           # r13 = n
	movsd %xmm0, %xmm15      # xmm15 = alpha
	mov %rcx, %r14           # r14 = A
	mov %r8, %r15            # r15 = B
	
	xor %r9, %r9             # r9 = j (column index for B)
.loop_j:
	cmp %r13, %r9
	jge .done
	
	# Process column j of B
	# r10 = i (row index)
	mov $0, %r10
	
.loop_i:
	cmp %r12, %r10
	jge .next_j
	
	# Compute index: B[i, j] at r15 + (i * n + j) * 8
	mov %r10, %rax
	imul %r13, %rax
	add %r9, %rax
	lea (%r15, %rax, 8), %rbx  # rbx = address of B[i, j]
	
	# Load B[i, j]
	movsd (%rbx), %xmm0
	
	# Sum contribution from A^T[i, k] * B[k, j] for k > i
	# A^T[i, k] = A[k, i]
	xorpd %xmm1, %xmm1      # xmm1 = accumulator (sum)
	
	mov %r10, %r11           # r11 = i
	add $1, %r11             # start from i+1
	
.loop_k:
	cmp %r12, %r11
	jge .sum_done
	
	# Load A[k, i] at r14 + (k * m + i) * 8
	mov %r11, %rax
	imul %r12, %rax
	add %r10, %rax
	movsd (%r14, %rax, 8), %xmm2
	
	# Load B[k, j] at r15 + (k * n + j) * 8
	mov %r11, %rax
	imul %r13, %rax
	add %r9, %rax
	movsd (%r15, %rax, 8), %xmm3
	
	# Accumulate: xmm1 += xmm2 * xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	
	add $1, %r11
	jmp .loop_k
	
.sum_done:
	# Add B[i, j] to the sum
	addsd %xmm0, %xmm1
	
	# Multiply by alpha
	mulsd %xmm15, %xmm1
	
	# Store result back to B[i, j]
	movsd %xmm1, (%rbx)
	
	add $1, %r10
	jmp .loop_i
	
.next_j:
	add $1, %r9
	jmp .loop_j
	
.done:
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
