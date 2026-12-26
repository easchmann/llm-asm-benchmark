# mm2 - x86-64 (System V AMD64), GNU as, AT&T syntax
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes: tmp = alpha * A * B ;  D = beta * D + tmp * C
# (row-major matrices: A ni x nk, B nk x nj, C nj x nl, tmp ni x nj, D ni x nl)
#
# Entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
#   xmm0 = alpha, xmm1 = beta
#   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
#
# Only SSE2/AVX/AVX2 instructions are used; no calls are made.

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# stack args now: B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)

	# Move sizes into callee-saved registers
	movq	%rdi, %rbx		# rbx = ni
	movq	%rsi, %r12		# r12 = nj
	movq	%rdx, %r13		# r13 = nk
	movq	%rcx, %r14		# r14 = nl

	# Row strides in bytes
	leaq	0(,%rsi,8), %rsi	# rsi = snj = 8*nj (stride of tmp and B rows)
	leaq	0(,%rdx,8), %rdx	# rdx = snk = 8*nk (stride of A rows)

	# Phase-1 vector bound: largest multiple of 4 columns, in bytes
	movq	%rsi, %rbp
	andq	$-32, %rbp		# rbp = snj & -32 = 8*(nj & ~3)

	# Vector constants
	vbroadcastsd	%xmm1, %ymm15	# ymm15 = {beta,beta,beta,beta}
	vxorpd	%ymm12, %ymm12, %ymm12	# ymm12 = 0

# ---------------------------------------------------------------------------
# Phase 1: tmp = alpha * A * B
#   r15 = i, r11 = tmpRow (walking, += snj per row)
#   r10 = Aptr   (walking, += 8 per k => += snk per row automatically)
#   per row: rcx = k counter (nk), rdi = Brow (walking, += snj per k)
# ---------------------------------------------------------------------------
	xorl	%r15d, %r15d		# i = 0
	movq	%r8, %r11		# r11 = tmpRow = tmp
	movq	%r9, %r10		# r10 = Aptr = A
.Lp1_row:
	# Zero tmp row i: tmp[i][0..nj) = 0
	xorl	%eax, %eax		# rax = jOff
.Lp1_zvec:
	cmpq	%rbp, %rax
	jae	.Lp1_zscal
	vmovupd	%ymm12, (%r11,%rax)
	addq	$32, %rax
	jmp	.Lp1_zvec
.Lp1_zscal:
	cmpq	%rsi, %rax
	jae	.Lp1_zdone
	vmovsd	%xmm12, (%r11,%rax)
	addq	$8, %rax
	jmp	.Lp1_zscal
.Lp1_zdone:

	# Accumulate: for k in 0..nk-1: tmp[i][:] += (alpha*A[i][k]) * B[k][:]
	movq	%r13, %rcx		# rcx = nk (>= 1)
	movq	56(%rsp), %rdi		# rdi = Brow = B
.Lp1_k:
	vmulsd	(%r10), %xmm0, %xmm8	# xmm8 = alpha * A[i][k]
	vbroadcastsd	%xmm8, %ymm8	# ymm8 = that scalar in all 4 lanes
	xorl	%eax, %eax
.Lp1_vec:				# 4 columns per iteration
	cmpq	%rbp, %rax
	jae	.Lp1_scal
	vmovupd	(%r11,%rax), %ymm9	# tmp[i][j..j+3]
	vmulpd	(%rdi,%rax), %ymm8, %ymm10	# a * B[k][j..j+3]
	vaddpd	%ymm10, %ymm9, %ymm9
	vmovupd	%ymm9, (%r11,%rax)
	addq	$32, %rax
	jmp	.Lp1_vec
.Lp1_scal:				# remaining nj & 3 columns
	cmpq	%rsi, %rax
	jae	.Lp1_kdone
	vmovsd	(%r11,%rax), %xmm9
	vmulsd	(%rdi,%rax), %xmm8, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmovsd	%xmm9, (%r11,%rax)
	addq	$8, %rax
	jmp	.Lp1_scal
.Lp1_kdone:
	addq	%rsi, %rdi		# Brow += snj  (next row of B)
	addq	$8, %r10		# Aptr += 8    (next A[i][k])
	decq	%rcx
	jnz	.Lp1_k

	addq	%rsi, %r11		# tmpRow += snj (next row of tmp)
	incq	%r15
	cmpq	%rbx, %r15
	jb	.Lp1_row

# ---------------------------------------------------------------------------
# Phase 2: D = beta * D + tmp * C
#   rcx = snl, r14 = jbound2 = snl & -32
#   r15 = i, rdi = Drow (walking, += snl per row)
#   r10 = Tptr  (walking, += 8 per k => += snj per row automatically)
#   per row: r13 = k counter (nj), r11 = Crow (walking, += snl per k)
# ---------------------------------------------------------------------------
	leaq	0(,%r14,8), %rcx	# rcx = snl = 8*nl
	movq	%rcx, %r14
	andq	$-32, %r14		# r14 = snl & -32 = 8*(nl & ~3)

	movq	72(%rsp), %rdi		# rdi = Drow = D
	movq	%r8, %r10		# r10 = Tptr = tmp
	xorl	%r15d, %r15d		# i = 0
.Lp2_row:
	# Scale D row i by beta (reads initial D values exactly once)
	xorl	%eax, %eax
.Lp2_bvec:
	cmpq	%r14, %rax
	jae	.Lp2_bscal
	vmovupd	(%rdi,%rax), %ymm9
	vmulpd	%ymm15, %ymm9, %ymm9
	vmovupd	%ymm9, (%rdi,%rax)
	addq	$32, %rax
	jmp	.Lp2_bvec
.Lp2_bscal:
	cmpq	%rcx, %rax
	jae	.Lp2_bdone
	vmovsd	(%rdi,%rax), %xmm9
	vmulsd	%xmm1, %xmm9, %xmm9
	vmovsd	%xmm9, (%rdi,%rax)
	addq	$8, %rax
	jmp	.Lp2_bscal
.Lp2_bdone:

	# Accumulate: for k in 0..nj-1: D[i][:] += tmp[i][k] * C[k][:]
	movq	%r12, %r13		# r13 = nj (>= 1)
	movq	64(%rsp), %r11		# r11 = Crow = C
.Lp2_k:
	vmovsd	(%r10), %xmm8		# t = tmp[i][k]
	vbroadcastsd	%xmm8, %ymm8	# ymm8 = {t,t,t,t}
	xorl	%eax, %eax
.Lp2_vec:				# 4 columns per iteration
	cmpq	%r14, %rax
	jae	.Lp2_scal
	vmovupd	(%rdi,%rax), %ymm9	# D[i][j..j+3]
	vmulpd	(%r11,%rax), %ymm8, %ymm10	# t * C[k][j..j+3]
	vaddpd	%ymm10, %ymm9, %ymm9
	vmovupd	%ymm9, (%rdi,%rax)
	addq	$32, %rax
	jmp	.Lp2_vec
.Lp2_scal:				# remaining nl & 3 columns
	cmpq	%rcx, %rax
	jae	.Lp2_kdone
	vmovsd	(%rdi,%rax), %xmm9
	vmulsd	(%r11,%rax), %xmm8, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmovsd	%xmm9, (%rdi,%rax)
	addq	$8, %rax
	jmp	.Lp2_scal
.Lp2_kdone:
	addq	%rcx, %r11		# Crow += snl (next row of C)
	addq	$8, %r10		# Tptr += 8   (next tmp[i][k])
	decq	%r13
	jnz	.Lp2_k

	addq	%rcx, %rdi		# Drow += snl (next row of D)
	incq	%r15
	cmpq	%rbx, %r15
	jb	.Lp2_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
