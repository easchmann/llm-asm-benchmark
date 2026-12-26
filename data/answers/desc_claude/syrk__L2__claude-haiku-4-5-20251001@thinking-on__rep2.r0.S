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
	
	xor r8, r8              # i = 0
.Lloop_i:
	cmp r8, rdi
	jge .Ldone
	
	# Precompute offset for row i of A (in elements)
	mov r11, r8
	imul r11, rsi           # r11 = i * m
	
	xor r9, r9              # j = 0
.Lloop_j:
	cmp r9, r8
	jg .Lnext_i
	
	# Compute dot product of A[i] and A[j]
	xorpd xmm2, xmm2       # dot_prod = 0
	xor r10, r10            # k = 0
	
.Lloop_k:
	cmp r10, rsi
	jge .Lupdate_c
	
	# Load A[i][k]
	mov rax, r11
	add rax, r10
	movsd xmm3, [rcx + rax*8]
	
	# Load A[j][k]
	mov rax, r9
	imul rax, rsi
	add rax, r10
	movsd xmm4, [rcx + rax*8]
	
	# Accumulate: dot_prod += A[i][k] * A[j][k]
	mulsd xmm3, xmm4
	addsd xmm2, xmm3
	
	inc r10
	jmp .Lloop_k
	
.Lupdate_c:
	# Calculate index of C[i][j] (in elements)
	mov rax, r8
	imul rax, rdi
	add rax, r9
	
	# Load C[i][j]
	movsd xmm3, [rdx + rax*8]
	
	# Compute: alpha * dot_prod + beta * C[i][j]
	movapd xmm4, xmm2
	mulsd xmm4, xmm0        # alpha * dot_prod
	mulsd xmm3, xmm1        # beta * C[i][j]
	addsd xmm4, xmm3
	
	# Store result
	movsd [rdx + rax*8], xmm4
	
	inc r9
	jmp .Lloop_j
	
.Lnext_i:
	inc r8
	jmp .Lloop_i
	
.Ldone:
	ret
