	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Prologue: save 7th argument and callee-saved registers
	mov	r10, [rsp+8]      # r10 = r (7th arg on stack)
	push	rbx
	push	rbp
	push	r12
	push	r13
	push	r14
	push	r15

	mov	r12, rdi          # r12 = m
	mov	r13, rsi          # r13 = n
	mov	r14, rdx          # r14 = A
	mov	r15, rcx          # r15 = s
	mov	rbx, r8           # rbx = q
	mov	rbp, r9           # rbp = p
	# r10 = r

	# ========== Part 1: s = A^T * r ==========
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]

	# Zero out s[0..m-1]
	mov	rax, r12
	and	rax, rax, -4      # rax = m & ~3
	mov	rcx, rax
	shr	rcx, 2            # rcx = m/4
	vzeroaps	ymm0
	lea	rdi, [r15]
.Lzero_vec:
	test	rcx, rcx
	jz	.Lzero_tail
	vmovupd	ymmword ptr [rdi], ymm0
	add	rdi, 32
	dec	rcx
	jmp	.Lzero_vec
.Lzero_tail:
	mov	rcx, r12
	and	rcx, rcx, 3       # rcx = m mod 4
.Lzero_s:
	test	rcx, rcx
	jz	.Lp1_accum
	vzeroaps	xmm0
	movsd	qword ptr [rdi], xmm0
	add	rdi, 8
	dec	rcx
	jmp	.Lzero_s

.Lp1_accum:
	# For each row i: for each group of 4 cols: s[j..j+3] += A[i*m+j..j+3] * r[i]
	mov	rax, r13          # outer loop: i = 0..n-1
	test	rax, rax
	jz	.Lpart2
	lea	rdi, [r14]        # rdi = A row pointer

.Lp1_outer:
	vbroadcastsd	ymm0, [r10 + rax*8]   # ymm0 = [r[i], r[i], r[i], r[i]]
	lea	rsi, [r15]          # rsi = s pointer (reset per row)
	mov	rcx, r12
	shr	rcx, 2            # rcx = m/4 (number of vector groups)

.Lp1_inner:
	test	rcx, rcx
	jz	.Lp1_tail
	vmovupd	ymm1, [rdi]       # ymm1 = A[i*m+j .. i*m+j+3]
	add	rdi, 32
	vmulpd	ymm1, ymm1, ymm0  # ymm1 = A * r[i]
	vmovupd	ymm2, [rsi]       # ymm2 = s[j..j+3]
	vaddpd	ymm1, ymm1, ymm2  # ymm1 = A*r[i] + s
	vmovupd	ymmword ptr [rsi], ymm1
	add	rsi, 32
	dec	rcx
	jmp	.Lp1_inner

.Lp1_tail:
	mov	rcx, r12
	and	rcx, rcx, 3       # rcx = m mod 4 (remaining scalars)
.Lp1_scalar:
	test	rcx, rcx
	jz	.Lp1_next_row
	movsd	xmm1, [rdi]
	add	rdi, 8
	mulsd	xmm1, xmm1, xmm0    # xmm0[0] = r[i]
	addsd	xmm1, xmm1, [rsi]
	movsd	qword ptr [rsi], xmm1
	add	rsi, 8
	dec	rcx
	jmp	.Lp1_scalar

.Lp1_next_row:
	dec	rax
	jne	.Lp1_outer

	# ========== Part 2: q = A * p ==========
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]

.Lpart2:
	mov	rax, r13          # outer loop: i = 0..n-1
	test	rax, rax
	jz	.Ldone
	lea	rdi, [r14]        # rdi = A row pointer

.Lp2_outer:
	vzeroaps	ymm1          # ymm1 = 0 (accumulator for dot product)
	lea	rsi, [rbp]        # rsi = p pointer
	mov	rcx, r12
	shr	rcx, 2            # rcx = m/4

.Lp2_inner:
	test	rcx, rcx
	jz	.Lp2_tail
	vmovupd	ymm0, [rdi]       # ymm0 = A[i*m+j .. j+3]
	add	rdi, 32
	vmovupd	ymm3, [rsi]       # ymm3 = p[j..j+3]
	add	rsi, 32
	vmulpd	ymm0, ymm0, ymm3  # ymm0 = A * p
	vaddpd	ymm1, ymm1, ymm0  # acc += A*p
	dec	rcx
	jmp	.Lp2_inner

.Lp2_tail:
	mov	rcx, r12
	and	rcx, rcx, 3
.Lp2_scalar:
	test	rcx, rcx
	jz	.Lp2_store
	movsd	xmm0, [rdi]
	add	rdi, 8
	mulsd	xmm0, xmm0, [rsi]
	add	rsi, 8
	addsd	xmm1, xmm1, xmm0
	dec	rcx
	jmp	.Lp2_scalar

.Lp2_store:
	movsd	qword ptr [rbx], xmm1   # q[i] = accumulated dot product
	add	rbx, 8
	dec	rax
	jne	.Lp2_outer

.Ldone:
	# Epilogue
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbp
	pop	rbx
	ret

	.size bicg, .-bicg
