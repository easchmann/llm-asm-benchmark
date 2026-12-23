	.file	"mm2.s"
	.text
	.globl	mm2
	.type	mm2, @function
	.align 16

mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%rbx
	sub	$16, %rsp
	and	$-16, %rsp    # ensure 16-byte alignment (though we don't use aligned vector ops heavily)

	# Arguments at entry:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# xmm0 = alpha, xmm1 = beta
	# r8 = tmp, r9 = A
	# [rbp+8] = B, [rbp+16] = C, [rbp+24] = D
	# (After push rbp and mov rsp rbp, original rsp becomes rbp, so original stack args shift by 8)
	# Actually: at function entry, rsp points to B (first stack arg).
	# After push %rbp: [rsp] = old rbp, rsp = old rsp - 8
	# After mov %rsp, %rbp: rbp = old rsp - 8
	# So original [old_rsp+0] = B is at [rbp+8]
	# Original [old_rsp+8] = C is at [rbp+16]
	# Original [old_rsp+16] = D is at [rbp+24]

	# Save all arguments to callee-saved registers and stack
	mov	%rdi, %r11      # r11 = ni
	mov	%rsi, %r10      # r10 = nj
	mov	%rdx, %r12      # r12 = nk
	mov	%rcx, %r13      # r13 = nl
	mov	%r8, %r14       # r14 = tmp
	mov	%r9, %r15       # r15 = A
	mov	[rbp+8], %rbx   # rbx = B
	mov	[rbp+16], %r12  # wait, r12 is already nk. Let me use different registers.

	# Let me redo register allocation:
	# r11 = ni
	# r10 = nj
	# r12 = nk
	# r13 = nl
	# r14 = tmp
	# r15 = A
	# rbx = B
	# r9 = C (reuse r9)
	# r8 = D (reuse r8)

	mov	%r8, %r14       # r14 = tmp
	mov	%r9, %r15       # r15 = A
	mov	[rbp+8], %rbx   # rbx = B
	mov	[rbp+16], %r9   # r9 = C
	mov	[rbp+24], %r8   # r8 = D

	# Save alpha and beta
	movsd	%xmm0, -8(%rbp)    # alpha
	movsd	%xmm1, -16(%rbp)   # beta

	# =====================
	# Step 1: D = beta * D (in place)
	# =====================
	mov	$0, %rcx          # i = 0
.scale_d_outer:
	cmp	%r11, %rcx
	jge	.done_scale_d
	# Row i of D: D + i * nl
	# D is in r8, nl is in r13
	mov	%r13, %rax
	imul	%rcx, %rax
	add	%r8, %rax         # rax = &D[i*nl]

	mov	$0, %rdx          # l = 0
.scale_d_inner:
	cmp	%r13, %rdx
	jge	.done_scale_d_inner
	# D[i*nl+l] *= beta
	# Load beta
	movsd	-16(%rbp), %xmm0
	mulsd	(%rax,%rdx,8), %xmm0
	movsd	%xmm0, (%rax,%rdx,8)
	inc	%rdx
	jmp	.scale_d_inner
.done_scale_d_inner:
	inc	%rcx
	jmp	.scale_d_outer
.done_scale_d:

	# =====================
	# Step 2: tmp = alpha * A * B
	# For i in [0,ni), j in [0,nj):
	#   sum = 0
	#   for k in [0,nk): sum += A[i*nk+k] * B[k*nj+j]
	#   tmp[i*nj+j] = alpha * sum
	# =====================
	movsd	-8(%rbp), %xmm6    # xmm6 = alpha

	mov	$0, %rcx          # i = 0
.ab_outer_i:
	cmp	%r11, %rcx
	jge	.done_ab
	# i is in rcx
	# Base of row i in A: A + i * nk
	mov	%r12, %rax
	imul	%rcx, %rax
	add	%r15, %rax         # rax = &A[i*nk]

	mov	$0, %rdx          # j = 0
.ab_outer_j:
	cmp	%r10, %rdx
	jge	.done_ab_j
	# j is in rdx
	# Base of column j in B: B + j (stride nj)
	# We need to compute sum over k of A[i*nk+k] * B[k*nj+j]

	pxor	%xmm0, %xmm0     # sum = 0
	mov	$0, %rsi          # k = 0
.ab_inner_k:
	cmp	%r12, %rsi
	jge	.done_ab_k
	# A[i*nk+k] is at rax + rsi*8
	# B[k*nj+j] is at B + k*nj + j = rbx + rsi*r10*8 + rdx*8
	# Load A element
	movsd	(%rax,%rsi,8), %xmm1
	# Load B element: B + (rsi * nj + j) * 8
	mov	%r10, %rax2
	imul	%rsi, %rax2
	add	%rdx, %rax2
	movsd	(%rbx,%rax2,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	inc	%rsi
	jmp	.ab_inner_k
.done_ab_k:
	# tmp[i*nj+j] = alpha * sum
	# tmp base: r14, index: (i * nj + j) * 8
	mov	%r10, %rax
	imul	%rcx, %rax
	add	%rdx, %rax
	mulsd	%xmm6, %xmm0
	movsd	%xmm0, (%r14,%rax,8)

	inc	%rdx
	jmp	.ab_outer_j
.done_ab_j:
	inc	%rcx
	jmp	.ab_outer_i
.done_ab:

	# =====================
	# Step 3: D += tmp * C
	# For i in [0,ni), l in [0,nl):
	#   sum = 0
	#   for j in [0,nj): sum += tmp[i*nj+j] * C[j*nl+l]
	#   D[i*nl+l] += sum
	# =====================
	mov	$0, %rcx          # i = 0
.tc_outer_i:
	cmp	%r11, %rcx
	jge	.done_tc
	# i is in rcx
	# Base of row i in tmp: tmp + i * nj
	mov	%r10, %rax
	imul	%rcx, %rax
	add	%r14, %rax         # rax = &tmp[i*nj]

	mov	$0, %rdx          # l = 0
	tc_outer_l:
	cmp	%r13, %rdx
	jge	.done_tc_l
	# l is in rdx
	# Compute sum over j of tmp[i*nj+j] * C[j*nl+l]
	pxor	%xmm0, %xmm0     # sum = 0
	mov	$0, %rsi          # j = 0
	tc_inner_j:
	cmp	%r10, %rsi
	jge	.done_tc_j
	# tmp[i*nj+j] is at rax + rsi*8
	# C[j*nl+l] is at C + (j*nl + l)*8
	movsd	(%rax,%rsi,8), %xmm1
	# C element: r9 + (rsi * r13 + rdx) * 8
	mov	%r13, %rax2
	imul	%rsi, %rax2
	add	%rdx, %rax2
	movsd	(%r9,%rax2,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	inc	%rsi
	jmp	.tc_inner_j
.done_tc_j:
	# D[i*nl+l] += sum
	# D is in r8, index: (i * nl + l) * 8
	mov	%r13, %rax
	imul	%rcx, %rax
	add	%rdx, %rax
	addsd	(%r8,%rax,8), %xmm0
	movsd	%xmm0, (%r8,%rax,8)

	inc	%rdx
	jmp	.tc_outer_l
.done_tc_l:
	inc	%rcx
	jmp	.tc_outer_i
.done_tc:

	# Epilogue
	add	$16, %rsp
	pop	%rbx
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	pop	%rbp
	ret

	.size	mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
