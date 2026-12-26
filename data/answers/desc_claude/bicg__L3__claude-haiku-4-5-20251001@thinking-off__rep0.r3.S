	.text
	.globl bicg
	.type bicg, @function

bicg:
	push %rbp
	mov %rsp, %rbp
	push %r12              # Save r12
	sub $8, %rsp           # Align stack to 16 bytes
	
	# Arguments:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# rbp+16 = r
	
	mov 16(%rbp), %r10     # r10 = r (7th argument)
	
	# Compute s = A^T * r
	# For each column j of A (0 to m-1):
	#   s[j] = sum over i of A[i*m + j] * r[i]
	
	xor %r11, %r11         # r11 = j (column index)
.L_s_loop:
	cmp %rdi, %r11         # if j >= m, done
	jge .L_s_done
	
	vxorpd %ymm0, %ymm0, %ymm0   # accumulator for s[j]
	xor %rax, %rax         # rax = i (row index)
	
.L_s_inner:
	cmp %rsi, %rax         # if i >= n, done with this column
	jge .L_s_inner_done
	
	# Compute offset: A[i*m + j] = A + (i*m + j)*8
	mov %rax, %r12
	imul %rdi, %r12        # r12 = i*m
	add %r11, %r12         # r12 = i*m + j
	
	vmovsd (%rdx,%r12,8), %xmm1   # xmm1 = A[i*m + j]
	vmovsd (%r10,%rax,8), %xmm2   # xmm2 = r[i]
	vmulsd %xmm2, %xmm1, %xmm1    # xmm1 = A[i*m + j] * r[i]
	vaddsd %xmm1, %xmm0, %xmm0    # xmm0 += xmm1
	
	inc %rax
	jmp .L_s_inner
	
.L_s_inner_done:
	vmovsd %xmm0, (%rcx,%r11,8)   # s[j] = xmm0
	inc %r11
	jmp .L_s_loop
	
.L_s_done:
	# Compute q = A * p
	# For each row i of A (0 to n-1):
	#   q[i] = sum over j of A[i*m + j] * p[j]
	
	xor %r11, %r11         # r11 = i (row index)
.L_q_loop:
	cmp %rsi, %r11         # if i >= n, done
	jge .L_q_done
	
	vxorpd %ymm0, %ymm0, %ymm0   # accumulator for q[i]
	xor %rax, %rax         # rax = j (column index)
	
.L_q_inner:
	cmp %rdi, %rax         # if j >= m, done with this row
	jge .L_q_inner_done
	
	# Compute offset: A[i*m + j] = A + (i*m + j)*8
	mov %r11, %r12
	imul %rdi, %r12        # r12 = i*m
	add %rax, %r12         # r12 = i*m + j
	
	vmovsd (%rdx,%r12,8), %xmm1   # xmm1 = A[i*m + j]
	vmovsd (%r9,%rax,8), %xmm2    # xmm2 = p[j]
	vmulsd %xmm2, %xmm1, %xmm1    # xmm1 = A[i*m + j] * p[j]
	vaddsd %xmm1, %xmm0, %xmm0    # xmm0 += xmm1
	
	inc %rax
	jmp .L_q_inner
	
.L_q_inner_done:
	vmovsd %xmm0, (%r8,%r11,8)    # q[i] = xmm0
	inc %r11
	jmp .L_q_loop
	
.L_q_done:
	add $8, %rsp
	pop %r12               # Restore r12
	pop %rbp
	ret
