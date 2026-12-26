# void gemver(long n, double alpha, double beta, double *A,
#              const double *u1, const double *v1,
#              const double *u2, const double *v2,
#              double *w, double *x, const double *y, const double *z)
#
# System V AMD64, GNU assembler, AT&T syntax.
# AVX / AVX2 (256-bit) only; no AVX-512, no function calls.
#
# Stack args on entry: w at 8(%rsp), x at 16, y at 24, z at 32
# (after the return address).  Five pushes = 40 bytes, so they
# are read at 48/56/64/72(%rsp).

	.text
	.globl gemver
	.type gemver, @function
gemver:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	48(%rsp), %r10		# w
	mov	56(%rsp), %r11		# x
	mov	64(%rsp), %rbx		# y
	mov	72(%rsp), %r12		# z

	# Keep only the low double's meaning: broadcast alpha/beta so every
	# lane is a defined value (upper bits of xmm0/xmm1 on entry unknown).
	vbroadcastsd	%xmm0, %ymm15		# alpha in all lanes
	vbroadcastsd	%xmm1, %ymm14		# beta in all lanes

	mov	%rdi, %r15
	and	$-4, %r15		# r15 = n & -4  (vector loop limit)

# ------------------------------------------------------------------
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
	xor	%r14d, %r14d		# i = 0
.L1_row:
	mov	%r14, %rax
	shl	$3, %rax
	imul	%rdi, %rax		# rax = 8*i*n
	lea	(%rsi,%rax), %r13	# r13 = &A[i][0]
	vbroadcastsd	(%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd	(%r8,%r14,8), %ymm3	# u2[i]
	xor	%eax, %eax		# j = 0
.L1_vec:
	# test-first loop: never executes when r15 == 0 (n < 4)
	cmp	%r15, %rax
	jge	.L1_tail
	vmovupd	(%r13,%rax,8), %ymm0	# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm4	# v1[j..]
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	(%r9,%rax,8), %ymm5	# v2[j..]
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rax,8)
	add	$4, %rax
	jmp	.L1_vec
.L1_tail:
	cmp	%rdi, %rax
	jge	.L1_next
	vmovsd	(%r13,%rax,8), %xmm0
	vmovsd	(%rcx,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rax,8)
	inc	%rax
	jmp	.L1_tail
.L1_next:
	inc	%r14
	cmp	%rdi, %r14
	jl	.L1_row

# ------------------------------------------------------------------
# Step 2: x[c] += beta * A[r][c] * y[r]   (sweep r over rows)
# ------------------------------------------------------------------
	xor	%r14d, %r14d		# r = 0
.L2_row:
	mov	%r14, %rax
	shl	$3, %rax
	imul	%rdi, %rax
	lea	(%rsi,%rax), %r13	# r13 = &A[r][0]
	vbroadcastsd	(%rbx,%r14,8), %ymm5	# y[r]
	vmulpd	%ymm14, %ymm5, %ymm5	# beta * y[r] in all lanes
	xor	%eax, %eax		# c = 0
.L2_vec:
	cmp	%r15, %rax
	jge	.L2_tail
	vmovupd	(%r11,%rax,8), %ymm0	# x[c..]
	vmovupd	(%r13,%rax,8), %ymm1	# A[r][c..]
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	add	$4, %rax
	jmp	.L2_vec
.L2_tail:
	cmp	%rdi, %rax
	jge	.L2_next
	vmovsd	(%r11,%rax,8), %xmm0
	vmovsd	(%r13,%rax,8), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	inc	%rax
	jmp	.L2_tail
.L2_next:
	inc	%r14
	cmp	%rdi, %r14
	jl	.L2_row

# ------------------------------------------------------------------
# Step 3: x[c] += z[c]
# ------------------------------------------------------------------
	xor	%eax, %eax		# c = 0
.L3_vec:
	cmp	%r15, %rax
	jge	.L3_tail
	vmovupd	(%r11,%rax,8), %ymm0
	vaddpd	(%r12,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	add	$4, %rax
	jmp	.L3_vec
.L3_tail:
	cmp	%rdi, %rax
	jge	.L4_start
	vmovsd	(%r11,%rax,8), %xmm0
	vaddsd	(%r12,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	inc	%rax
	jmp	.L3_tail

# ------------------------------------------------------------------
# Step 4: w[i] += alpha * (sum_j A[i][j] * x[j])
# ------------------------------------------------------------------
.L4_start:
	xor	%r14d, %r14d		# i = 0
.L4_row:
	mov	%r14, %rax
	shl	$3, %rax
	imul	%rdi, %rax
	lea	(%rsi,%rax), %r13	# r13 = &A[i][0]
	vxorpd	%ymm0, %ymm0, %ymm0	# 4-lane vector accumulator
	vxorpd	%xmm8, %xmm8, %xmm8	# scalar accumulator for tail
	xor	%eax, %eax		# j = 0
.L4_vec:
	cmp	%r15, %rax
	jge	.L4_tail
	vmovupd	(%r13,%rax,8), %ymm1	# A[i][j..]
	vmovupd	(%r11,%rax,8), %ymm2	# x[j..]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %rax
	jmp	.L4_vec
.L4_tail:
	cmp	%rdi, %rax
	jge	.L4_reduce
	vmovsd	(%r13,%rax,8), %xmm1
	vmulsd	(%r11,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm8, %xmm8	# into separate scalar accum;
	inc	%rax			# (vaddsd would zero ymm0's
	jmp	.L4_tail		#  upper lanes!)
.L4_reduce:
	# horizontal sum of ymm0 -> total dot product (unambiguous order)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes: (a0+a2, a1+a3)
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 low = a1+a3
	vaddsd	%xmm1, %xmm0, %xmm0	# lane0 = sum of vector lanes
	vaddsd	%xmm8, %xmm0, %xmm0	# + scalar tail
	vmulpd	%xmm15, %xmm0, %xmm0	# * alpha
	vaddsd	(%r10,%r14,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%r14,8)
	inc	%r14
	cmp	%rdi, %r14
	jl	.L4_row

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
