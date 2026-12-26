	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Arguments (System V x86-64 calling convention):
	# rdi = ni (number of rows in A and C)
	# rsi = nj (number of columns in B and C)
	# rdx = nk (number of columns in A and rows in B)
	# xmm0 = alpha
	# xmm1 = beta
	# rcx = C pointer
	# r8 = A pointer
	# r9 = B pointer
	
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	
	# Save arguments
	mov %rdi, %r12		# ni
	mov %rsi, %r13		# nj
	mov %rdx, %r14		# nk
	movsd %xmm0, -8(%rsp)	# alpha (use stack)
	sub $16, %rsp
	movsd %xmm0, (%rsp)	# alpha on stack
	movsd %xmm1, 8(%rsp)	# beta on stack
	mov %rcx, %r15		# C pointer
	mov %r8, %rbx		# A pointer (rbx = A)
	# r9 already has B pointer
	
	xor %r10, %r10		# i = 0
	
.loop_i:
	cmp %r12, %r10		# if i >= ni, done
	jge .done
	
	xor %r11, %r11		# j = 0
	
.loop_j:
	cmp %r13, %r11		# if j >= nj, next i
	jge .next_i
	
	# Compute C[i*nj + j]
	# sum = 0
	pxor %xmm2, %xmm2	# xmm2 = sum (0)
	
	xor %r8, %r8		# k = 0
	
.loop_k:
	cmp %r14, %r8		# if k >= nk, done with k
	jge .sum_done
	
	# A[i*nk + k]
	mov %r10, %rax
	imul %r14, %rax		# i*nk
	add %r8, %rax		# i*nk + k
	movsd (%rbx, %rax, 8), %xmm3
	
	# B[k*nj + j]
	mov %r8, %rax
	imul %r13, %rax		# k*nj
	add %r11, %rax		# k*nj + j
	movsd (%r9, %rax, 8), %xmm4
	
	# sum += A[i*nk + k] * B[k*nj + j]
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	inc %r8
	jmp .loop_k
	
.sum_done:
	# C[i*nj + j] = alpha * sum + beta * C[i*nj + j]
	# C index = i*nj + j
	mov %r10, %rax
	imul %r13, %rax		# i*nj
	add %r11, %rax		# i*nj + j
	
	# Load C value
	movsd (%r15, %rax, 8), %xmm3
	
	# Load alpha and beta
	movsd (%rsp), %xmm0	# alpha
	movsd 8(%rsp), %xmm1	# beta
	
	# alpha * sum
	mulsd %xmm0, %xmm2
	
	# beta * C[i*nj + j]
	mulsd %xmm1, %xmm3
	
	# sum = alpha * sum + beta * C[i*nj + j]
	addsd %xmm3, %xmm2
	
	# Store result
	movsd %xmm2, (%r15, %rax, 8)
	
	inc %r11
	jmp .loop_j
	
.next_i:
	inc %r10
	jmp .loop_i
	
.done:
	add $16, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
