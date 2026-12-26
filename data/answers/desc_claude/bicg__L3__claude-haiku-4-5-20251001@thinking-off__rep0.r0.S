	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi = m, rsi = n
	# rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
	
	push %rbp
	mov %rsp, %rbp
	sub $32, %rsp
	
	# Save input parameters
	mov %rdi, -8(%rbp)    # m
	mov %rsi, -16(%rbp)   # n
	mov %rdx, -24(%rbp)   # A
	mov %rcx, -32(%rbp)   # s
	
	# rcx = s already
	# r8 = q already
	# r9 = p already
	# rax = r (from [rsp+40] relative to original rsp, which is [rbp+16])
	mov 16(%rbp), %rax
	
	mov %rdi, %r10        # r10 = m
	mov %rsi, %r11        # r11 = n
	mov %rdx, %r12        # r12 = A
	mov %rcx, %r13        # r13 = s
	mov %r8, %r14         # r14 = q
	mov %r9, %r15         # r15 = p
	# rax still holds r
	
	# First part: s = A^T * r
	# For each element j in s (0 to m-1):
	#   s[j] = sum over i (0 to n-1) of A[i*m + j] * r[i]
	
	xor %rcx, %rcx        # rcx = j (column index for s)
.L_s_loop:
	cmp %r10, %rcx        # j >= m?
	jge .L_s_done
	
	vxorpd %xmm0, %xmm0, %xmm0  # sum = 0.0
	xor %rdx, %rdx        # rdx = i (row index)
	
.L_s_inner:
	cmp %r11, %rdx        # i >= n?
	jge .L_s_inner_done
	
	# A[i*m + j] is at address A + (i*m + j)*8
	mov %rdx, %rsi
	imul %r10, %rsi       # rsi = i*m
	add %rcx, %rsi        # rsi = i*m + j
	shl $3, %rsi          # rsi = (i*m + j)*8
	
	vmovsd (%r12,%rsi), %xmm1    # xmm1 = A[i*m + j]
	vmovsd (%rax,%rdx,8), %xmm2  # xmm2 = r[i]
	vmulsd %xmm2, %xmm1, %xmm1   # xmm1 = A[i*m + j] * r[i]
	vaddsd %xmm1, %xmm0, %xmm0   # sum += A[i*m + j] * r[i]
	
	inc %rdx
	jmp .L_s_inner
	
.L_s_inner_done:
	# Store s[j]
	vmovsd %xmm0, (%r13,%rcx,8)  # s[j] = sum
	
	inc %rcx
	jmp .L_s_loop
	
.L_s_done:
	# Second part: q = A * p
	# For each element i in q (0 to n-1):
	#   q[i] = sum over j (0 to m-1) of A[i*m + j] * p[j]
	
	xor %rcx, %rcx        # rcx = i (row index for q)
	
.L_q_loop:
	cmp %r11, %rcx        # i >= n?
	jge .L_q_done
	
	vxorpd %xmm0, %xmm0, %xmm0  # sum = 0.0
	xor %rdx, %rdx        # rdx = j (column index)
	
.L_q_inner:
	cmp %r10, %rdx        # j >= m?
	jge .L_q_inner_done
	
	# A[i*m + j] is at address A + (i*m + j)*8
	mov %rcx, %rsi
	imul %r10, %rsi       # rsi = i*m
	add %rdx, %rsi        # rsi = i*m + j
	shl $3, %rsi          # rsi = (i*m + j)*8
	
	vmovsd (%r12,%rsi), %xmm1    # xmm1 = A[i*m + j]
	vmovsd (%r15,%rdx,8), %xmm2  # xmm2 = p[j]
	vmulsd %xmm2, %xmm1, %xmm1   # xmm1 = A[i*m + j] * p[j]
	vaddsd %xmm1, %xmm0, %xmm0   # sum += A[i*m + j] * p[j]
	
	inc %rdx
	jmp .L_q_inner
	
.L_q_inner_done:
	# Store q[i]
	vmovsd %xmm0, (%r14,%rcx,8)  # q[i] = sum
	
	inc %rcx
	jmp .L_q_loop
	
.L_q_done:
	mov %rbp, %rsp
	pop %rbp
	ret
