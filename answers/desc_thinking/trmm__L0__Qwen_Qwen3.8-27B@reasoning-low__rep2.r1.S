.code64
.globl trmm
.text
.type trmm, @function

trmm:
	push   rbp
	push   rbx
	push   r12
	push   r13
	push   r14
	push   r15
	sub    rsp, 16

	mov    r12, rdi         # r12 = m
	mov    r13, rsi         # r13 = n
	mov    r14, rdx         # r14 = A
	mov    r15, rcx         # r15 = B

	# Broadcast alpha (xmm0) to ymm3
	movq   [rsp], xmm0
	vbroadcastsd ymm3, [rsp]

	# rbp = (n & ~3) * 8  (byte length of vector-aligned part of each row)
	mov    rax, r13
	and    rax, -4
	shl    rax, 3
	mov    rbp, rax

	xor    r8, r8            # i = 0

.Louter:
	cmp    r8, r12
	jge    .Lend

	# r11 = B + i * n * 8
	mov    rax, r13
	mul    r8
	shl    rax, 3
	lea    r11, [r15 + rax]

	xor    r10, r10          # j_byte_offset = 0

.Lj_loop:
	vmovupd ymm0, [r11 + r10]

	lea    r9, [r8 + 1]     # k = i + 1

.Lk_loop:
	cmp    r9, r12
	jge    .Lstore_vec

	# a = A[k*m + i], broadcast to ymm1
	mov    rax, r12
	mul    r9
	add    rax, r8
	shl    rax, 3
	vbroadcastsd ymm1, [r14 + rax]

	# &B[k*n + j_block]
	mov    rax, r13
	mul    r9
	shl    rax, 3
	add    rax, r10

	# ymm0 += a * B[k*n + j_block]
	vmulpd  ymm2, ymm1, [r15 + rax]
	vaddpd  ymm0, ymm0, ymm2

	inc    r9
	jmp    .Lk_loop

.Lstore_vec:
	vmulpd  ymm0, ymm0, ymm3
	vmovupd [r11 + r10], ymm0

	add    r10, 32
	cmp    r10, rbp
	jl     .Lj_loop

	# Scalar tail: (n & 3) remaining elements
	mov    rax, r13
	and    rax, 3
	mov    rcx, rax
	test   rcx, rcx
	jz     .Lnext_i

	mov    r10, rbp

.Ltail:
	movsd  xmm2, [r11 + r10]
	lea    r9, [r8 + 1]

.Ltail_k:
	cmp    r9, r12
	jge    .Ltail_store

	mov    rax, r12
	mul    r9
	add    rax, r8
	shl    rax, 3
	movsd  xmm1, [r14 + rax]

	mov    rax, r13
	mul    r9
	shl    rax, 3
	add    rax, r10
	movsd  xmm0, [r15 + rax]
	vmulpd xmm0, xmm0, xmm1
	vaddpd xmm2, xmm2, xmm0

	inc    r9
	jmp    .Ltail_k

.Ltail_store:
	movsd  xmm0, [rsp]
	vmulpd xmm2, xmm2, xmm0
	movsd  [r11 + r10], xmm2

	add    r10, 8
	dec    rcx
	jnz    .Ltail

.Lnext_i:
	inc    r8
	jmp    .Louter

.Lend:
	add    rsp, 16
	pop    r15
	pop    r14
	pop    r13
	pop    r12
	pop    rbx
	pop    rbp
	ret

.size trmm, .-trmm
