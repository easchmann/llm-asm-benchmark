	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp	# align stack to 16 bytes (8 + 8 pushed registers)

	# Arguments:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = u1
	# rcx = v1
	# r8  = u2
	# r9  = v2
	# stack: w, x, y, z

	# Save n and pointers
	mov	%rdi, %r15	# n
	mov	%rsi, %r14	# A
	mov	%rdx, %r13	# u1
	mov	%rcx, %r12	# v1
	mov	%r8, %rbx	# u2
	mov	%r9, %rbp	# v2

	# Load stack arguments
	mov	16(%rsp), %r10	# w
	mov	24(%rsp), %r11	# x
	mov	32(%rsp), %rcx	# y
	mov	40(%rsp), %rdx	# z

	# Save these too
	mov	%r10, %rsi	# w
	mov	%r11, %rdi	# x
	mov	%rcx, %r9	# y
	mov	%rdx, %r8	# z

	# ---- Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ----
	# r14 = A, r15 = n, r13 = u1, r12 = v1, rbx = u2, rbp = v2

	# Loop over i
	xor	%r10, %r10	# i = 0
.L1_outer:
	cmp	%r15, %r10
	jge	.L1_done

	# Load u1[i] and u2[i] broadcast
	movsd	(%r13,%r10,8), %xmm2
	vbroadcastsd	%xmm2, %ymm2	# ymm2 = u1[i]
	movsd	(%rbx,%r10,8), %xmm3
	vbroadcastsd	%xmm3, %ymm3	# ymm3 = u2[i]

	# Compute base offset for A row i
	mov	%r10, %rax
	imul	%r15, %rax		# rax = i*n
	shl	$3, %rax		# rax = i*n*8 (byte offset)

	# Loop over j (vectorized, 4 at a time)
	xor	%r11, %r11	# j = 0
.L1_inner:
	# Check if enough elements remain (>=4)
	mov	%r15, %rax
	sub	%r11, %rax	# remaining = n - j
	cmp	$4, %rax
	jl	.L1_scalar

	# Load A[i*n+j .. +3]
	vmovupd	(%r14,%rax2,1), %ymm4	# Actually use pointer math: base + j*8

	# Compute proper addresses: row_base + j*8
	# We have row_base = r14 + (i*n << 3) computed as above, but we need it in a register
	# Recompute: use lea
	# For simplicity, we compute row_ptr in rcx
	mov	%r10, %rcx
	imul	%r15, %rcx
	lea	(%r14,%rcx,8), %rcx	# rcx = A + i*n*8

	# Access v1[j..j+3] and v2[j..j+3]
	vmovupd	(%r12,%r11,8), %ymm5	# v1[j..j+3]
	vmovupd	(%rbp,%r11,8), %ymm6	# v2[j..j+3]

	# multiply and add
	vmulpd	%ymm5, %ymm2, %ymm7	# u1[i]*v1[j]
	vmulpd	%ymm6, %ymm3, %ymm8	# u2[i]*v2[j]
	vaddpd	%ymm8, %ymm7, %ymm7	# sum of products
	vaddpd	%ymm7, %ymm4, %ymm4	# A += sum

	# Store back
	vmovupd	%ymm4, (%rcx,%r11,8)

	add	$4, %r11
	jmp	.L1_inner

.L1_scalar:
	cmp	%r15, %r11
	jge	.L1_next_i

	# scalar case
	mov	%r10, %rax
	imul	%r15, %rax
	lea	(%r14,%rax,8), %rcx	# row ptr

	movsd	(%r13,%r10,8), %xmm2	# u1[i]
	movsd	(%rbx,%r10,8), %xmm3	# u2[i]

.L1_scalar_loop:
	movsd	(%rcx,%r11,8), %xmm4	# A[i][j]
	movsd	(%r12,%r11,8), %xmm5	# v1[j]
	movsd	(%rbp,%r11,8), %xmm6	# v2[j]

	mulsd	%xmm5, %xmm2
	mulsd	%xmm6, %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2
	movsd	%xmm2, (%rcx,%r11,8)

	# Reset xmm2 and xmm3
	movsd	(%r13,%r10,8), %xmm2
	movsd	(%rbx,%r10,8), %xmm3

	inc	%r11
	cmp	%r15, %r11
	jl	.L1_scalar_loop

.L1_next_i:
	inc	%r10
	jmp	.L1_outer

.L1_done:

	# ---- Phase 2: x[i] += beta * sum_j ( A[j*n+i] * y[j] ) ----
	# beta in xmm1, y in r9, x in rdi, n in r15, A in r14

	# Loop i
	xor	%r10, %r10	# i
.L2_outer:
	cmp	%r15, %r10
	jge	.L2_done

	# Initialize accumulator for x[i]
	xorpd	%xmm4, %xmm4	# sum = 0.0

	# Loop j
	xor	%r11, %r11	# j
.L2_inner:
	cmp	%r15, %r11
	jge	.L2_x_update

	# A[j*n + i]
	mov	%r11, %rax
	imul	%r15, %rax
	add	%r10, %rax	# index = j*n + i
	movsd	(%r14,%rax,8), %xmm5	# A[j*n+i]
	movsd	(%r9,%r11,8), %xmm6	# y[j]
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4
	inc	%r11
	jmp	.L2_inner

.L2_x_update:
	# x[i] += beta * sum
	mulsd	%xmm1, %xmm4
	movsd	(%rdi,%r10,8), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rdi,%r10,8)
	inc	%r10
	jmp	.L2_outer

.L2_done:

	# ---- Phase 3: x[i] += z[i] ----
	mov	%r8, %rax	# z
	xor	%r10, %r10
.L3_loop:
	cmp	%r15, %r10
	jge	.L3_done
	movsd	(%rdi,%r10,8), %xmm4
	movsd	(%rax,%r10,8), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rdi,%r10,8)
	inc	%r10
	jmp	.L3_loop
.L3_done:

	# ---- Phase 4: w[i] += alpha * sum_j ( A[i*n+j] * x[j] ) ----
	# alpha in xmm0, x in rdi, w in rsi, n in r15, A in r14

	# Loop i
	xor	%r10, %r10
.L4_outer:
	cmp	%r15, %r10
	jge	.L4_done

	# row base for i
	mov	%r10, %rax
	imul	%r15, %rax
	lea	(%r14,%rax,8), %rcx	# row ptr

	# accumulator
	xorpd	%xmm4, %xmm4

	# loop j
	xor	%r11, %r11
.L4_inner:
	cmp	%r15, %r11
	jge	.L4_w_update
	movsd	(%rcx,%r11,8), %xmm5	# A[i*n+j]
	movsd	(%rdi,%r11,8), %xmm6	# x[j]
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm4
	inc	%r11
	jmp	.L4_inner

.L4_w_update:
	mulsd	%xmm0, %xmm4
	movsd	(%rsi,%r10,8), %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rsi,%r10,8)
	inc	%r10
	jmp	.L4_outer

.L4_done:

	# Restore and return
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size gemver, .-gemver
