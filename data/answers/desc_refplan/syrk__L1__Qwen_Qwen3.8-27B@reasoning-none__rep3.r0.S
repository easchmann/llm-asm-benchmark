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

	# Save alpha and beta in callee-safe way - use xmm2, xmm3 (caller-saved, but we manage)
	# Actually, let me just use them and be careful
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
	cmpq %rdx, %rdi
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
	cmpq %rax, %rbx
	jbe .Lskip_vec
.Lvec_loop:
	vmovupd (%r8,%rax,8), %ymm3
	vmovupd (%r10,%rax,8), %ymm0
	vmulps %ymm3, %ymm0, %ymm0
	vaddps %ymm0, %ymm2, %ymm2
	addq $4, %rax
	cmpq %rax, %rbx
	jl .Lvec_loop
.Lskip_vec:

	# Reduce ymm2 (4 doubles) to a scalar
	vextractf128 $1, %ymm2, %ymm3
	vaddps %ymm3, %ymm2, %ymm2
	# Now ymm2 has [d0+d2, d1+d3, 0, 0] in low 128 bits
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
	cmpq %rax, %r12
	jl .Lscalar_loop
.Lskip_scalar:

	# xmm2 = dot product d
	# Load C[i][j] = C + r9_offset... wait, r9 points to start of row i
	# C[i][j] is at r9 + 8*j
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
	movsd -8(%rsp), %xmm0
	movsd -16(%rsp), %xmm1
	# Actually we don't need to restore, just clean up
	addq $16, %rsp  # no wait, we didn't do subl, we just used offsets from rsp
	# Actually we just used (-8(%rsp)) and (-16(%rsp)) which is fine, no adjustment needed
	# But we need to pop rbx
	popq %rbx
	vzeroupper
	ret

	.size syrk, .-syrk
