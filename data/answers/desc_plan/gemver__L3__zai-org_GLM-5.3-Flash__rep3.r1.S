###############################################################################
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Phase 2: x[i]    += beta * (sum_j A[j][i]*y[j]) + z[i]      (uses updated A)
# Phase 3: w[i]    += alpha * (sum_j A[i][j]*x[j])           (uses updated x)
#
# GNU assembler, AT&T syntax, System V ABI, AVX (no FMA, no AVX-512).
#
# NOTE: VEX-128 instructions zero bits 255:128 of their destination, so scalar
# tail accumulations must never be folded into a live ymm accumulator lane.
# They are kept in dedicated pure-scalar registers instead.
###############################################################################

	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$24, %rsp			# keeps 16-byte alignment

	# spill scalar args (rsp is fixed from here on)
	vmovsd	%xmm0, (%rsp)			# alpha   at [rsp+0]
	vmovsd	%xmm1, 8(%rsp)			# beta    at [rsp+8]

	# stack-arg slots after prologue (48 push + 24 sub = 72 bytes):
	#   w at [rsp+80], x at [rsp+88], y at [rsp+96], z at [rsp+104]

	mov	%rdi, %rbx			# rbx = n
	mov	%rsi, %rbp			# rbp = A base
	mov	%rbx, %r12
	shl	$3, %r12			# r12 = 8*n (A row stride in bytes)

###############################################################################
# PHASE 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# outer loop over rows i; inner vectorized over j (rows are contiguous)
###############################################################################
	mov	%rdx, %r13			# r13 = u1 cursor (+8 per row)
	mov	%r8,  %r14			# r14 = u2 cursor (+8 per row)
	mov	%rsi, %r15			# r15 = current A row start (+8n)
	mov	%rcx, %r10			# r10 = v1 base
						# r9  = v2 base (kept)
	mov	%rbx, %rdi			# rdi = row counter
.Lp1_outer:
	vbroadcastsd (%r13), %ymm0		# ymm0 = u1[i] in all lanes
	vbroadcastsd (%r14), %ymm1		# ymm1 = u2[i] in all lanes

	mov	%r15, %rax			# rax = A element cursor
	mov	%r10, %rcx			# rcx = v1 cursor
	mov	%r9,  %rdx			# rdx = v2 cursor

	# vector body: floor(n/4) iterations
	mov	%rbx, %r8
	shr	$2, %r8
	je	.Lp1_tail
.Lp1_vec:
	vmovupd	(%rcx), %ymm2			# v1[j..j+3]
	vmovupd	(%rdx), %ymm3			# v2[j..j+3]
	vmulpd	%ymm0, %ymm2, %ymm4		# u1[i]*v1[j..]
	vmulpd	%ymm1, %ymm3, %ymm5		# u2[i]*v2[j..]
	vmovupd	(%rax), %ymm6			# A[i][j..]
	vaddpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%rax)
	add	$32, %rax
	add	$32, %rcx
	add	$32, %rdx
	dec	%r8
	jnz	.Lp1_vec
.Lp1_tail:
	# scalar tail: n & 3 elements (pure scalar regs, no ymm accumulator)
	mov	%rbx, %r8
	and	$3, %r8
	je	.Lp1_next
.Lp1_scal:
	vmovsd	(%rcx), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2		# u1[i]*v1[j]
	vmovsd	(%rdx), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3		# u2[i]*v2[j]
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%rax), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)
	add	$8, %rax
	add	$8, %rcx
	add	$8, %rdx
	dec	%r8
	jnz	.Lp1_scal
.Lp1_next:
	add	$8, %r13
	add	$8, %r14
	add	%r12, %r15
	dec	%rdi
	jnz	.Lp1_outer

###############################################################################
# PHASE 2:  x[i] += beta * sum_j A[j][i]*y[j] + z[i]
# Process 4 COLUMNS at a time so each A row chunk is contiguous.
# x and z are accessed by their BASE with the column index (r10); the slots
# hold base pointers, not cursors.
###############################################################################
	xor	%r10d, %r10d			# r10 = column index i
.Lp2_block:
	mov	%rbx, %rax
	sub	%r10, %rax			# remaining columns
	cmp	$4, %rax
	jb	.Lp2_tailstart

	# ---- full 4-column block: columns r10 .. r10+3 ----
	lea	(%rbp,%r10,8), %r15		# &A[0][i]
	mov	96(%rsp), %rcx			# y base
	mov	88(%rsp), %r14			# x base
	mov	104(%rsp), %rsi			# z base
	vbroadcastsd 8(%rsp), %ymm0		# beta (all lanes)
	mov	%rbx, %r11			# j counter
	vxorpd	%ymm2, %ymm2, %ymm2		# accumulator
.Lp2_j:
	vbroadcastsd (%rcx), %ymm1		# y[j] -> all lanes
	vmovupd	(%r15), %ymm3			# A[j][i .. i+3]
	vmulpd	%ymm1, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	add	%r12, %r15			# next row of A
	add	$8, %rcx
	dec	%r11
	jnz	.Lp2_j
	# scale and combine into x[i..i+3]
	vmulpd	%ymm0, %ymm2, %ymm2		# * beta
	vmovupd	(%r14,%r10,8), %ymm5		# x[i .. i+3]
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%rsi,%r10,8), %ymm6		# z[i .. i+3]
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r14,%r10,8)
	add	$4, %r10
	jmp	.Lp2_block

.Lp2_tailstart:
	test	%rax, %rax
	jz	.Lp2_done

	# ---- scalar tail: last n mod 4 columns ----
.Lp2_tcol:
	vxorpd	%xmm2, %xmm2, %xmm2		# scalar accumulator
	lea	(%rbp,%r10,8), %r15		# &A[0][i]
	mov	96(%rsp), %rcx			# y base
	mov	%rbx, %r11			# j counter
.Lp2_tj:
	vmovsd	(%rcx), %xmm1			# y[j]
	vmovsd	(%r15), %xmm3			# A[j][i]
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	add	%r12, %r15
	add	$8, %rcx
	dec	%r11
	jnz	.Lp2_tj
	vmovsd	8(%rsp), %xmm0			# beta
	vmulsd	%xmm0, %xmm2, %xmm2
	mov	88(%rsp), %r14			# x base
	vmovsd	(%r14,%r10,8), %xmm4		# x[i]
	vaddsd	%xmm2, %xmm4, %xmm4
	mov	104(%rsp), %rsi			# z base
	vmovsd	(%rsi,%r10,8), %xmm5		# z[i]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%r10,8)		# store x[i]
	inc	%r10
	dec	%rax
	jnz	.Lp2_tcol
.Lp2_done:

###############################################################################
# PHASE 3:  w[i] += alpha * sum_j A[i][j]*x[j]
# Vectorize the reduction over j within each contiguous row of A.
# The scalar tail accumulates into a DEDICATED scalar register (xmm6); it must
# not touch the low lane of ymm2 because VEX-128 ops zero the upper half.
###############################################################################
	mov	%rbx, %rdi			# row counter
	mov	%rbp, %r15			# A row start (+8n per row)
	mov	80(%rsp), %r13			# w cursor (+8 per row)
	mov	%rbx, %r10
	shr	$2, %r10			# r10 = vector count = n >> 2
	mov	%rbx, %r8
	and	$3, %r8				# r8  = scalar tail  = n & 3
.Lp3_row:
	vxorpd	%ymm2, %ymm2, %ymm2		# 4-lane accumulator
	vxorpd	%xmm6, %xmm6, %xmm6		# scalar tail accumulator
	mov	%r15, %rax			# A inner cursor
	mov	88(%rsp), %r14			# x base
	mov	%r14, %rcx			# x inner cursor
	mov	%r10, %r11
	test	%r11, %r11
	jz	.Lp3_tail8
.Lp3_vec:
	vmovupd	(%rax), %ymm3			# A[i][j..j+3]
	vmovupd	(%rcx), %ymm4			# x[j..j+3]
	vmulpd	%ymm4, %ymm3, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	add	$32, %rax
	add	$32, %rcx
	dec	%r11
	jnz	.Lp3_vec
.Lp3_tail8:
	mov	%r8, %r11
	test	%r11, %r11
	jz	.Lp3_hsum
.Lp3_scal:
	vmovsd	(%rax), %xmm3			# A[i][j]
	vmovsd	(%rcx), %xmm4			# x[j]
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6		# scalar-only accumulator
	add	$8, %rax
	add	$8, %rcx
	dec	%r11
	jnz	.Lp3_scal
.Lp3_hsum:
	# horizontal add of the 4 accumulator lanes
	vextractf128 $1, %ymm2, %xmm3		# xmm3 = {s2, s3}
	vaddpd	%xmm2, %xmm3, %xmm3		# xmm3 = {s0+s2, s1+s3}
	vhaddpd	%xmm3, %xmm3, %xmm3		# low lane = s0+s1+s2+s3
	vaddsd	%xmm6, %xmm3, %xmm3		# add scalar-tail sum
	# finish: w[i] += alpha * sum
	vmovsd	(%rsp), %xmm4			# alpha
	vmulsd	%xmm4, %xmm3, %xmm3
	vmovsd	(%r13), %xmm5			# w[i]
	vaddsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13)
	add	$8, %r13
	add	%r12, %r15
	dec	%rdi
	jnz	.Lp3_row

###############################################################################
# EPILOGUE
###############################################################################
	vzeroupper
	add	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
