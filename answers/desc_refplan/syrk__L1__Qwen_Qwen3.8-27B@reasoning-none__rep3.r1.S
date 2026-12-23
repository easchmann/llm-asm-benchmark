	.text
	.globl syrk
	.type syrk, @function

syrk:
	# Arguments (System V):
	# rdi = n
	# rsi = m
	# rdx = C
	# rcx = A
	# xmm0 = alpha
	# xmm1 = beta

	pushq %rbx

	# Save alpha and beta on stack
	movsd %xmm0, -8(%rsp)   # save alpha on stack
	movsd %xmm1, -16(%rsp)  # save beta on stack

	# Compute m & -4 for vectorization
	movq %rsi, %rbx
	andq $-4, %rbx

	# r9 = pointer to current row of C
	movq %rdx, %r9
	# r8 = pointer to current row i of A
	movq %rcx, %r8

	# i = 0
	movq $0, %rdx

.Louter_loop:
	cmpq %rdi, %rdx
	je .Lend_outer

	# j = 0
	movq $0, %r11
	# r10 = pointer to row j of A
	movq %rcx, %r10

.Linner_loop:
	cmpq %rdx, %r11
	jg .Lend_inner

	# Compute dot product d = sum_k A[i][k] * A[j][k]
	vxorps %ymm2, %ymm2, %ymm2

	# Vector part: k from 0 to rbx-1, step 4
	movq $0, %rax
	cmpq %rbx, %rax
	jbe .Lskip_vec
.Lvec_loop:
	vmovupd (%r8,%rax,8), %ymm3
	vmovupd (%r10,%rax,8), %ymm0
	vmulps %ymm3, %ymm0, %ymm0
	vaddps %ymm0, %ymm2, %ymm2
	addq $4, %rax
	cmpq %rbx, %rax
	jl .Lvec_loop
.Lskip_vec:

	# Reduce ymm2 (4 doubles) to a scalar
	# ymm2 = [a, b, c, d] (each 64-bit)
	# We want a+b+c+d
	# vextractf128 $1, %ymm2, %xmm3  -> xmm3 = [c, d] (low 128 bits)
	# But vextractf128 is: vextractf128 imm8, src (ymm), dst (xmm)
	# Syntax: vextractf128 $1, %ymm2, %xmm3
	vextractf128 $1, %ymm2, %xmm3
	vaddps %xmm3, %xmm2, %xmm2
	# Now xmm2 = [a+c, b+d] in low 128 bits
	# Use shufpd to get [a+c, b+d] and [b+d, a+c] then add? 
	# Actually simpler: movhlps %xmm2, %xmm3 -> xmm3 = [b+d, a+c] (upper 64-bit moved to low)
	# Wait, movhlps moves high double to low double. So if xmm2 = [a+c, b+d, x, y], movhlps gives [b+d, ...]
	# Then vaddsd %xmm3, %xmm2, %xmm2 adds low doubles: (a+c) + (b+d)
	movhlps %xmm2, %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	# xmm2 holds the sum of the vector part

	# Scalar part: k from rbx to m-1
	movq %rbx, %rax
	movq %rsi, %r12
	cmpq %rax, %r12
	jbe .Lskip_scalar
.Lscalar_loop:
	movsd (%r8,%rax,8), %xmm0
	movsd (%r10,%rax,8), %xmm1
	vmulpd %xmm0, %xmm1, %xmm1
	vaddpd %xmm1, %xmm2, %xmm2
	addq $1, %rax
	cmpq %r12, %rax
	jl .Lscalar_loop
.Lskip_scalar:

	# xmm2 = dot product d
	# Load C[i][j] = C row i, col j: r9 + 8*j
	movsd (%r9,%r11,8), %xmm0
	# xmm0 = C[i][j]

	# Load beta
	movsd -16(%rsp), %xmm1
	# xmm1 = beta

	# Compute beta * C[i][j]
	vmulpd %xmm1, %xmm0, %xmm0
	# xmm0 = beta * C[i][j]

	# Load alpha
	movsd -8(%rsp), %xmm1
	# xmm1 = alpha

	# Compute alpha * d
	vmulpd %xmm1, %xmm2, %xmm2
	# xmm2 = alpha * d

	# Add
	vaddpd %xmm0, %xmm2, %xmm0
	# xmm0 = beta*C[i][j] + alpha*d

	# Store to C[i][j]
	movsd %xmm0, (%r9,%r11,8)

	# Advance r10 (row j pointer) by 8*m
	movq %rsi, %rax
	shlq $3, %rax
	addq %rax, %r10

	# j++
	addq $1, %r11
	jmp .Linner_loop

.Lend_inner:
	# Advance r9 (C row pointer) by 8*n
	movq %rdi, %rax
	shlq $3, %rax
	addq %rax, %r9

	# Advance r8 (A row i pointer) by 8*m
	movq %rsi, %rax
	shlq $3, %rax
	addq %rax, %r8

	# i++
	addq $1, %rdx
	jmp .Louter_loop

.Lend_outer:
.Lend:
	popq %rbx
	vzeroupper
	ret

	.size syrk, .-syrk
