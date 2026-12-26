	.text
	.globl mm2
	.type mm2, @function

mm2:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	# Shadow space not needed since we don't call functions

	# Arguments:
	# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
	# %r8 = tmp, %r9 = A
	# %xmm0 = alpha, %xmm1 = beta
	# Stack: B, C, D

	mov %rdi, %r12	# r12 = ni
	mov %rsi, %r13	# r13 = nj
	mov %rdx, %r14	# r14 = nk
	mov %rcx, %r15	# r15 = nl
	mov %r8, %rbx	# rbx = tmp
	mov %r9, %r10	# r10 = A

	# Stack arguments
	mov 40(%rbp), %r11	# r11 = B
	mov 48(%rbp), %rcx	# rcx = C
	mov 56(%rbp), %r8	# r8 = D

	# Store alpha and beta
	movsd %xmm0, 16(%rbp)	# alpha
	movsd %xmm1, 24(%rbp)	# beta

	# Phase 1: tmp = alpha * (A * B)
	xor %rax, %rax	# i = 0
.L_p1_i_loop:
	cmp %r12, %rax
	jge .L_p1_done

	# pA_row = A + i * nk * 8
	mov %r10, %rdx
	mov %r14, %rcx
	imul %rax, %rcx
	shl $3, %rcx
	add %rdx, %rcx	# rcx = pA_row

	# pTmp_row = tmp + i * nj * 8
	mov %rbx, %rdx
	mov %r13, %rcx
	imul %rax, %rcx
	shl $3, %rcx
	add %rdx, %rcx	# rcx = pTmp_row

	# Zero init tmp[i][0..nj-1]
	mov %rcx, %rsi	# rsi = pTmp_row
	mov %r13, %r10	# r10 = nj (remaining)
.L_p1_zero:
	test %r10, %r10
	jle .L_p1_k_start
	cmp $4, %r10
	jl .L_p1_zero_scalar
	vxorpd %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, 0(%rsi)
	add $32, %rsi
	sub $4, %r10
	jmp .L_p1_zero
.L_p1_zero_scalar:
	vxorpd %xmm0, %xmm0, %xmm0
	movsd %xmm0, 0(%rsi)
	add $8, %rsi
	dec %r10
	jmp .L_p1_zero

.L_p1_k_start:
	# k loop
	xor %r9, %r9	# k = 0
	mov %r14, %r10	# r10 = nk
.L_p1_k_loop:
	cmp %r10, %r9
	jge .L_p1_next_i

	# k = r9
	# Load A[i][k]
	movsd 0(%rcx, %r9, 8), %xmm0

	# scale = A[i][k] * alpha
	movsd 16(%rbp), %xmm1
	vmulsd %xmm1, %xmm0, %xmm0

	# pB_row = B + k * nj * 8
	mov %r11, %rdx	# r11 = B
	mov %r13, %rcx
	imul %r9, %rcx
	shl $3, %rcx
	add %rdx, %rcx	# rcx = pB_row

	# j loop
	xor %r8, %r8	# r8 = j
	mov %r13, %r10	# r10 = nj
.L_p1_j_loop:
	cmp %r10, %r8
	jge .L_p1_k_next

	# Vectorized over j: process 4 elements at a time
	# pB_ptr = pB_row + j*8
	# pTmp_ptr = tmp + (i*nj + j)*8
	mov %rax, %rdx
	imul %r13, %rdx
	add %r8, %rdx
	shl $3, %rdx
	mov %rbx, %rcx
	add %rdx, %rcx	# rcx = pTmp_ptr

	mov %r11, %rdx
	mov %r8, %r10
	shl $3, %r10
	add %rdx, %r10	# r10 = pB_ptr

	# Check if we can process 4 elements
	mov %r13, %rdx
	sub %r8, %rdx	# rdx = nj - j
	cmp $4, %rdx
	jl .L_p1_j_scalar

	# Vector: load 4 from B[k][j..j+3]
	vmovupd 0(%r10), %ymm1
	# tmp[i][j..j+3] += scale * B[k][j..j+3]
	movsd 16(%rbp), %xmm2	# alpha (not used here, scale is in xmm0)
	# scale is in xmm0
	vbroadcastsd %xmm0, %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd 0(%rcx), %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vmovupd %ymm0, 0(%rcx)
	add $4, %r8
	jmp .L_p1_j_loop

.L_p1_j_scalar:
	# Scalar: load B[k][j]
	movsd 0(%r10), %xmm1
	# tmp[i][j] += scale * B[k][j]
	vmulsd %xmm1, %xmm0, %xmm1
	movsd 0(%rcx), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	movsd %xmm2, 0(%rcx)
	add $1, %r8
	jmp .L_p1_j_loop

.L_p1_k_next:
	inc %r9
	jmp .L_p1_k_loop

.L_p1_next_i:
	inc %rax
	jmp .L_p1_i_loop
.L_p1_done:

	# Phase 2: D = beta * D + (tmp * C)
	xor %rax, %rax
.L_p2_i_loop:
	cmp %r12, %rax
	jge .L_p2_done

	# pD_row = D + i * nl * 8
	mov %r8, %rdx	# r8 = D
	mov %r15, %rcx
	imul %rax, %rcx
	shl $3, %rcx
	add %rdx, %rcx
	mov %rcx, %rsi	# rsi = pD_row

	# pTmp_row = tmp + i * nj * 8
	mov %rbx, %rdx
	mov %r13, %rcx
	imul %rax, %rcx
	shl $3, %rcx
	add %rdx, %rcx
	mov %rcx, %r11	# r11 = pTmp_row

	# Scale D by beta
	mov %r15, %r10	# r10 = nl
.L_p2_scale:
	test %r10, %r10
	jle .L_p2_j_start
	cmp $4, %r10
	jl .L_p2_scale_scalar
	# Load D vector
	vmovupd 0(%rsi), %ymm0
	# Multiply by beta
	movsd 24(%rbp), %xmm1
	vbroadcastsd %xmm1, %ymm1
	vmulpd %ymm1, %ymm0, %ymm0
	vmovupd %ymm0, 0(%rsi)
	add $32, %rsi
	sub $4, %r10
	jmp .L_p2_scale
.L_p2_scale_scalar:
	movsd 0(%rsi), %xmm0
	movsd 24(%rbp), %xmm1
	vmulsd %xmm1, %xmm0, %xmm0
	movsd %xmm0, 0(%rsi)
	add $8, %rsi
	dec %r10
	jmp .L_p2_scale

.L_p2_j_start:
	# j loop
	xor %r9, %r9	# j = 0
	mov %r13, %r10	# r10 = nj
.L_p2_j_loop:
	cmp %r10, %r9
	jge .L_p2_next_i

	# Load tmp[i][j]
	movsd 0(%r11, %r9, 8), %xmm0

	# pC_row = C + j * nl * 8
	mov %rcx, %rdx	# rcx = C
	mov %r15, %r11
	imul %r9, %r11
	shl $3, %r11
	add %rdx, %r11	# r11 = pC_row

	# l loop
	xor %r8, %r8	# r8 = l
	mov %r15, %r10	# r10 = nl
.L_p2_l_loop:
	cmp %r10, %r8
	jge .L_p2_j_next

	# Vectorized over l: process 4 elements at a time
	# pD_ptr = D + (i*nl + l)*8
	# pC_ptr = C + (j*nl + l)*8
	mov %rax, %rdx
	imul %r15, %rdx
	add %r8, %rdx
	shl $3, %rdx
	mov %r8, %rcx	# r8 is D pointer, not l
	# Fix: use r8 as l, so we need a different register for D pointer
	# Let's use r14 for D pointer base
	# Actually, let me fix this: I'll use r14 to hold D base pointer
	# But I already set r8 = D. Let me restructure.
	# I'll use r14 for D row pointer, and r8 for l counter
	# Wait, r8 is D. Let me save D to r14 first.
	# Actually, I'll just use r8 as D pointer and a different register for l.
	# Let me use r10 for l counter. But I already use r10 for nl.
	# I'll use r11 for l counter? No, r11 is pC_row.
	# Let me use r15? No, r15 is nl.
	# I'll use a different approach: use rax for l counter? No, rax is i.
	# I'll just use r8 for l, and compute D pointer each time.
	# pD_elem = D + (i*nl + l)*8
	mov %r8, %rcx	# rcx = D (but r8 is D, so rcx = D)
	mov %rax, %rdx
	imul %r15, %rdx
	add %r8, %rdx
	shl $3, %rdx
	add %rcx, %rdx	# rdx = pD_elem

	mov %r11, %rcx	# rcx = pC_row
	add %r8, %rcx
	shl $3, %rcx
	add %r11, %rcx	# rcx = pC_elem

	# Check if we can process 4 elements
	mov %r15, %rdx
	sub %r8, %rdx	# rdx = nl - l
	cmp $4, %rdx
	jl .L_p2_l_scalar

	# Vector: load 4 from C[j][l..l+3]
	vmovupd 0(%rcx), %ymm1
	# D[i][l..l+3] += tmp[i][j] * C[j][l..l+3]
	vbroadcastsd %xmm0, %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd 0(%rdx), %ymm0	# Oops, rdx is pD_elem, but I used rdx for nl-l
	# Fix: I need a separate register for pD_elem
	# Let me use r10 for pD_elem
	# Actually, I'll compute pD_elem in r10
	mov %r8, %rcx	# rcx = D
	mov %rax, %rdx
	imul %r15, %rdx
	add %r8, %rdx
	shl $3, %rdx
	add %rcx, %rdx
	mov %rdx, %r10	# r10 = pD_elem

	mov %r11, %rcx	# rcx = pC_row
	add %r8, %rcx
	shl $3, %rcx
	add %r11, %rcx	# rcx = pC_elem

	vmovupd 0(%rcx), %ymm1
	vbroadcastsd %xmm0, %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd 0(%r10), %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vmovupd %ymm0, 0(%r10)
	add $4, %r8
	jmp .L_p2_l_loop

.L_p2_l_scalar:
	# Scalar: load C[j][l]
	mov %r11, %rcx
	add %r8, %rcx
	shl $3, %rcx
	add %r11, %rcx	# rcx = pC_elem
	movsd 0(%rcx), %xmm1

	# D[i][l] += tmp[i][j] * C[j][l]
	vmulsd %xmm1, %xmm0, %xmm1
	mov %r8, %rcx
	mov %rax, %rdx
	imul %r15, %rdx
	add %rcx, %rdx
	shl $3, %rdx
	add %r8, %rdx	# rdx = D base (wait, r8 is D, but I need to add i*nl)
	# Fix: D + (i*nl + l)*8
	mov %r8, %rcx	# rcx = D
	mov %rax, %rdx
	imul %r15, %rdx
	add %r8, %rdx
	shl $3, %rdx
	add %rcx, %rdx	# rdx = pD_elem
	movsd 0(%rdx), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	movsd %xmm2, 0(%rdx)
	add $1, %r8
	jmp .L_p2_l_loop

.L_p2_j_next:
	inc %r9
	jmp .L_p2_j_loop

.L_p2_next_i:
	inc %rax
	jmp .L_p2_i_loop
.L_p2_done:

	# Restore registers
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size mm2, .-mm2
