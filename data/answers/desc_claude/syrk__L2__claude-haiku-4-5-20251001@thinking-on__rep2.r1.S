.globl syrk

syrk:
	# rdi = n
	# rsi = m
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = C (pointer to n x n matrix, row-major)
	# rcx = A (pointer to n x m matrix, row-major)
	#
	# Computes: C = alpha * A * A^T + beta * C (lower triangle only)
	
	xorq %r8, %r8               # i = 0
.Lloop_i:
	cmpq %rdi, %r8
	jge .Ldone
	
	# Precompute offset for row i of A (in elements)
	movq %r8, %r11
	imulq %rsi, %r11            # r11 = i * m
	
	xorq %r9, %r9               # j = 0
.Lloop_j:
	cmpq %r8, %r9
	jg .Lnext_i
	
	# Compute dot product of A[i] and A[j]
	xorpd %xmm2, %xmm2         # dot_prod = 0
	xorq %r10, %r10             # k = 0
	
.Lloop_k:
	cmpq %rsi, %r10
	jge .Lupdate_c
	
	# Load A[i][k]
	movq %r11, %rax
	addq %r10, %rax
	movsd (%rcx, %rax, 8), %xmm3
	
	# Load A[j][k]
	movq %r9, %rax
	imulq %rsi, %rax
	addq %r10, %rax
	movsd (%rcx, %rax, 8), %xmm4
	
	# Accumulate: dot_prod += A[i][k] * A[j][k]
	mulsd %xmm4, %xmm3
	addsd %xmm3, %xmm2
	
	incq %r10
	jmp .Lloop_k
	
.Lupdate_c:
	# Calculate index of C[i][j] (in elements)
	movq %r8, %rax
	imulq %rdi, %rax
	addq %r9, %rax
	
	# Load C[i][j]
	movsd (%rdx, %rax, 8), %xmm3
	
	# Compute: alpha * dot_prod + beta * C[i][j]
	movapd %xmm2, %xmm4
	mulsd %xmm0, %xmm4         # alpha * dot_prod
	mulsd %xmm1, %xmm3         # beta * C[i][j]
	addsd %xmm3, %xmm4
	
	# Store result
	movsd %xmm4, (%rdx, %rax, 8)
	
	incq %r9
	jmp .Lloop_j
	
.Lnext_i:
	incq %r8
	jmp .Lloop_i
	
.Ldone:
	ret
