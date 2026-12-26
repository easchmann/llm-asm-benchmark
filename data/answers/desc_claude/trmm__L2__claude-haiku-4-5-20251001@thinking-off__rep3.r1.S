	.text
	.globl trmm
	.type trmm, @function
trmm:
	# Arguments (System V x86-64 calling convention):
	# rdi = m (number of rows/cols of A)
	# rsi = n (number of columns of B)
	# xmm0 = alpha (double)
	# rdx = A (pointer to m x m matrix, row-major)
	# rcx = B (pointer to m x n matrix, row-major)
	
	# We compute B = alpha * A^T * B
	# A is unit lower triangular
	# A^T is unit upper triangular
	
	push %rbx
	push %r12
	push %r13
	push %r14
	
	mov %rdi, %r12           # r12 = m
	mov %rsi, %r13           # r13 = n
	movsd %xmm0, -8(%rsp)    # Store alpha on stack temporarily
	mov %rdx, %r14           # r14 = A
	
	# Check if m or n is 0
	cmp $0, %r12
	jle .done
	cmp $0, %r13
	jle .done
	
	xor %r9, %r9             # r9 = j (column index for B)
.loop_j:
	cmp %r13, %r9
	jge .done
	
	# For column j, process rows from 0 to m-1
	mov $0, %r10             # r10 = i (row index)
	
.loop_i:
	cmp %r12, %r10
	jge .next_j
	
	# Compute B[i, j] = alpha * (B[i, j] + sum_{k=i+1}^{m-1} A[k, i] * B[k, j])
	
	# Load B[i, j]
	# Address: rcx + (i * n + j) * 8
	mov %r10, %rax
	imul %r13, %rax
	add %r9, %rax
	movsd (%rcx, %rax, 8), %xmm1   # xmm1 = B[i, j]
	
	# Accumulate sum of A[k, i] * B[k, j] for k > i
	xorpd %xmm2, %xmm2              # xmm2 = sum accumulator
	
	mov %r10, %r11                  # r11 = k, start from i+1
	add $1, %r11
	
.loop_k:
	cmp %r12, %r11
	jge .sum_done
	
	# Load A[k, i]: A is m x m row-major
	# Address: r14 + (k * m + i) * 8
	mov %r11, %rax
	imul %r12, %rax
	add %r10, %rax
	movsd (%r14, %rax, 8), %xmm3    # xmm3 = A[k, i]
	
	# Load B[k, j]
	# Address: rcx + (k * n + j) * 8
	mov %r11, %rax
	imul %r13, %rax
	add %r9, %rax
	movsd (%rcx, %rax, 8), %xmm4    # xmm4 = B[k, j]
	
	# Accumulate: xmm2 += xmm3 * xmm4
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	add $1, %r11
	jmp .loop_k
	
.sum_done:
	# Add B[i, j] to sum: xmm2 = xmm2 + xmm1
	addsd %xmm1, %xmm2
	
	# Multiply by alpha: xmm2 *= alpha
	movsd -8(%rsp), %xmm0
	mulsd %xmm0, %xmm2
	
	# Store result back to B[i, j]
	mov %r10, %rax
	imul %r13, %rax
	add %r9, %rax
	movsd %xmm2, (%rcx, %rax, 8)
	
	add $1, %r10
	jmp .loop_i
	
.next_j:
	add $1, %r9
	jmp .loop_j
	
.done:
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
