	.text
	.globl	gemver
	.type	gemver, @function
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 args:
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2,
#   stack (at entry): w [rsp+8], x [rsp+16], y [rsp+24], z [rsp+32]
#
# Register use after prologue:
#   rdi = n (kept), rsi = A base (kept),
#   rbx = w, r12 = x, r13 = y, r14 = z,
#   rbp = n & ~3 (4-wide vector bound), r15 = 8*n (row stride, bytes),
#   rax = current row pointer into A, r10 = i, r11 = j,
#   ymm8 = alpha x4, ymm9 = beta x4,
#   ymm2/ymm3 = per-row broadcasts, ymm4-ymm6 = temporaries.
gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# stack args, offsets shifted by 48 due to the 6 pushes
	movq	56(%rsp), %rbx		# w
	movq	64(%rsp), %r12		# x
	movq	72(%rsp), %r13		# y
	movq	80(%rsp), %r14		# z

	vbroadcastsd %xmm0, %ymm8	# alpha in all 4 lanes (low lane = scalar alpha)
	vbroadcastsd %xmm1, %ymm9	# beta  in all 4 lanes (low lane = scalar beta)
	movq	%rdi, %rbp
	andq	$-4, %rbp		# rbp = n & ~3
	leaq	(,%rdi,8), %r15		# r15 = 8*n

	# ---------- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------
	xorl	%r10d, %r10d		# i = 0
	movq	%rsi, %rax		# row pointer = A
.Lp1_outer:
	cmpq	%rdi, %r10
	jge	.Lp1_done
	vbroadcastsd (%rdx,%r10,8), %ymm2	# u1[i]
	vbroadcastsd (%r8,%r10,8),  %ymm3	# u2[i]
	xorl	%r11d, %r11d		# j = 0
.Lp1_vec:
	cmpq	%rbp, %r11
	jge	.Lp1_tail
	vmovupd	(%rcx,%r11,8), %ymm4	# v1[j..j+3]
	vmulpd	%ymm4, %ymm2, %ymm4	# u1[i]*v1[j]
	vmovupd	(%r9,%r11,8),  %ymm5	# v2[j..j+3]
	vmulpd	%ymm5, %ymm3, %ymm5	# u2[i]*v2[j]
	vmovupd	(%rax,%r11,8), %ymm6	# A[i][j..j+3]
	vaddpd	%ymm4, %ymm6, %ymm6	# (A + u1*v1)
	vaddpd	%ymm5, %ymm6, %ymm6	# (  + u2*v2)
	vmovupd	%ymm6, (%rax,%r11,8)
	addq	$4, %r11
	jmp	.Lp1_vec
.Lp1_tail:
	cmpq	%rdi, %r11
	jge	.Lp1_next
	vmovsd	(%rcx,%r11,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vmovsd	(%r9,%r11,8),  %xmm5
	vmulsd	%xmm5, %xmm3, %xmm5
	vmovsd	(%rax,%r11,8), %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%rax,%r11,8)
	addq	$1, %r11
	jmp	.Lp1_tail
.Lp1_next:
	addq	%r15, %rax		# next row of A
	addq	$1, %r10
	jmp	.Lp1_outer
.Lp1_done:

	# ---------- Phase 2a: x[j] += beta * A[i][j] * y[i]  (i outer) ----------
	xorl	%r10d, %r10d		# i = 0
	movq	%rsi, %rax		# row pointer = A
.Lp2_outer:
	cmpq	%rdi, %r10
	jge	.Lp2_done
	vbroadcastsd (%r13,%r10,8), %ymm2	# y[i]
	xorl	%r11d, %r11d		# j = 0
.Lp2_vec:
	cmpq	%rbp, %r11
	jge	.Lp2_tail
	vmovupd	(%rax,%r11,8), %ymm4	# A[i][j..j+3]
	vmulpd	%ymm9, %ymm4, %ymm4	# beta * A[i][j]
	vmulpd	%ymm2, %ymm4, %ymm4	#        * y[i]
	vmovupd	(%r12,%r11,8), %ymm5	# x[j..j+3]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r12,%r11,8)
	addq	$4, %r11
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%rdi, %r11
	jge	.Lp2_next
	vmovsd	(%rax,%r11,8), %xmm4
	vmulsd	%xmm9, %xmm4, %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r12,%r11,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%r11,8)
	addq	$1, %r11
	jmp	.Lp2_tail
.Lp2_next:
	addq	%r15, %rax
	addq	$1, %r10
	jmp	.Lp2_outer
.Lp2_done:

	# ---------- Phase 2b: x[j] += z[j] ----------
	xorl	%r11d, %r11d		# j = 0
.Lp2b_vec:
	cmpq	%rbp, %r11
	jge	.Lp2b_tail
	vmovupd	(%r14,%r11,8), %ymm4	# z[j..j+3]
	vmovupd	(%r12,%r11,8), %ymm5	# x[j..j+3]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r12,%r11,8)
	addq	$4, %r11
	jmp	.Lp2b_vec
.Lp2b_tail:
	cmpq	%rdi, %r11
	jge	.Lp2b_done
	vmovsd	(%r14,%r11,8), %xmm4
	vmovsd	(%r12,%r11,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%r11,8)
	addq	$1, %r11
	jmp	.Lp2b_tail
.Lp2b_done:

	# ---------- Phase 3: w[i] += alpha * sum_j A[i][j]*x[j] ----------
	xorl	%r10d, %r10d		# i = 0
	movq	%rsi, %rax		# row pointer = A
.Lp3_outer:
	cmpq	%rdi, %r10
	jge	.Lp3_done
	vxorpd	%ymm5, %ymm5, %ymm5	# 4 partial sums = 0
	xorl	%r11d, %r11d		# j = 0
.Lp3_vec:
	cmpq	%rbp, %r11
	jge	.Lp3_reduce
	vmovupd	(%rax,%r11,8), %ymm4	# A[i][j..j+3]
	vmulpd	%ymm8, %ymm4, %ymm4	# alpha * A[i][j]
	vmovupd	(%r12,%r11,8), %ymm6	# x[j..j+3]
	vmulpd	%ymm6, %ymm4, %ymm4	#        * x[j]
	vaddpd	%ymm4, %ymm5, %ymm5
	addq	$4, %r11
	jmp	.Lp3_vec
.Lp3_reduce:
	vextractf128 $1, %ymm5, %xmm6	# high 128 bits
	vaddpd	%xmm6, %xmm5, %xmm5	# two lanes
	vunpckhpd %xmm5, %xmm5, %xmm6	# lane1 -> low of xmm6
	vaddsd	%xmm6, %xmm5, %xmm5	# scalar partial sum in xmm5
.Lp3_tail:
	cmpq	%rdi, %r11
	jge	.Lp3_store
	vmovsd	(%rax,%r11,8), %xmm4
	vmulsd	%xmm8, %xmm4, %xmm4	# alpha * A[i][j]
	vmovsd	(%r12,%r11,8), %xmm6
	vmulsd	%xmm6, %xmm4, %xmm4	#        * x[j]
	vaddsd	%xmm4, %xmm5, %xmm5
	addq	$1, %r11
	jmp	.Lp3_tail
.Lp3_store:
	vmovsd	(%rbx,%r10,8), %xmm4	# w[i]
	vaddsd	%xmm5, %xmm4, %xmm4	# w[i] + dot
	vmovsd	%xmm4, (%rbx,%r10,8)
	addq	%r15, %rax		# next row of A
	addq	$1, %r10
	jmp	.Lp3_outer
.Lp3_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
