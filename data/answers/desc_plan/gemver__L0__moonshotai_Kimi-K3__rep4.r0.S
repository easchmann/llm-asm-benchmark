	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r13		# r13 = n
	leaq	(,%r13,8), %rbp		# rbp = 8*n (row stride / byte length of a row)
	movq	%rbp, %rax
	andq	$-32, %rax		# rax = 8*(n & ~3): vector-loop byte bound

	movq	56(%rsp), %rbx		# rbx = w
	movq	64(%rsp), %r12		# r12 = x
	movq	72(%rsp), %r14		# r14 = y
	movq	80(%rsp), %r15		# r15 = z

	# Keep scalar copies of alpha/beta in the red zone and build vector splats.
	# (This differs slightly from the plan: ymm temps clobber xmm0/xmm1, so the
	#  scalar tails of phases 2 and 4 reload alpha/beta from these slots.)
	vmovsd	%xmm0, -8(%rsp)
	vmovsd	%xmm1, -16(%rsp)
	vbroadcastsd -8(%rsp), %ymm14	# ymm14 = (alpha,alpha,alpha,alpha)
	vbroadcastsd -16(%rsp), %ymm15	# ymm15 = (beta,beta,beta,beta)

	# ---------- Phase 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ----------
	movq	%rsi, %rdi		# rdi = &A[0][0]
	xorl	%r10d, %r10d		# i = 0
.Lp1_outer:
	cmpq	%r13, %r10
	jge	.Lp1_done
	vmovsd	(%rdx,%r10,8), %xmm5	# xmm5 = u1[i]
	vbroadcastsd (%rdx,%r10,8), %ymm13
	vmovsd	(%r8,%r10,8), %xmm6	# xmm6 = u2[i]
	vbroadcastsd (%r8,%r10,8), %ymm12
	xorl	%r11d, %r11d		# j byte offset = 0
.Lp1_vec:
	cmpq	%rax, %r11
	jge	.Lp1_tail
	vmovupd	(%rcx,%r11), %ymm0	# v1[j..j+3]
	vmovupd	(%r9,%r11), %ymm1	# v2[j..j+3]
	vmovupd	(%rdi,%r11), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm0, %ymm13, %ymm3	# u1[i]*v1[j]
	vaddpd	%ymm3, %ymm2, %ymm2	# A + u1*v1
	vmulpd	%ymm1, %ymm12, %ymm3	# u2[i]*v2[j]
	vaddpd	%ymm3, %ymm2, %ymm2	# (A + u1*v1) + u2*v2  (C order, bit-exact)
	vmovupd	%ymm2, (%rdi,%r11)
	addq	$32, %r11
	jmp	.Lp1_vec
.Lp1_tail:
	cmpq	%rbp, %r11
	jge	.Lp1_rowdone
	vmovsd	(%rdi,%r11), %xmm2
	vmulsd	(%rcx,%r11), %xmm5, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	(%r9,%r11), %xmm6, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%r11)
	addq	$8, %r11
	jmp	.Lp1_tail
.Lp1_rowdone:
	incq	%r10
	addq	%rbp, %rdi		# next row of A
	jmp	.Lp1_outer
.Lp1_done:

	# ---------- Phase 2 (interchanged): x[i] += beta*A[j*n+i]*y[j] ----------
	vmovsd	-16(%rsp), %xmm1	# reload scalar beta (phase 1 ymm temps clobbered xmm0/xmm1)
	movq	%rsi, %rdi		# rdi = &A[0][0]
	xorl	%r10d, %r10d		# j = 0
.Lp2_outer:
	cmpq	%r13, %r10
	jge	.Lp2_done
	vmovsd	(%r14,%r10,8), %xmm7	# xmm7 = y[j]
	vbroadcastsd (%r14,%r10,8), %ymm13
	xorl	%r11d, %r11d		# i byte offset = 0
.Lp2_vec:
	cmpq	%rax, %r11
	jge	.Lp2_tail
	# use ymm2/ymm3 only: keeps xmm1 (beta) alive for the scalar tail
	vmovupd	(%rdi,%r11), %ymm2	# A[j][i..i+3]
	vmulpd	%ymm15, %ymm2, %ymm2	# beta*A
	vmulpd	%ymm13, %ymm2, %ymm2	# (beta*A)*y[j]   (C order, bit-exact)
	vmovupd	(%r12,%r11), %ymm3	# x[i..i+3]
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r12,%r11)
	addq	$32, %r11
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%rbp, %r11
	jge	.Lp2_rowdone
	vmovsd	(%rdi,%r11), %xmm2	# A[j][i]
	vmulsd	%xmm1, %xmm2, %xmm2	# beta*A
	vmulsd	%xmm7, %xmm2, %xmm2	# *y[j]
	vmovsd	(%r12,%r11), %xmm3	# x[i]
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r12,%r11)
	addq	$8, %r11
	jmp	.Lp2_tail
.Lp2_rowdone:
	incq	%r10
	addq	%rbp, %rdi		# next row of A
	jmp	.Lp2_outer
.Lp2_done:

	# ---------- Phase 3: x[i] += z[i] ----------
	xorl	%r11d, %r11d
.Lp3_vec:
	cmpq	%rax, %r11
	jge	.Lp3_tail
	vmovupd	(%r12,%r11), %ymm0
	vaddpd	(%r15,%r11), %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%r11)
	addq	$32, %r11
	jmp	.Lp3_vec
.Lp3_tail:
	cmpq	%rbp, %r11
	jge	.Lp3_done
	vmovsd	(%r12,%r11), %xmm2
	vaddsd	(%r15,%r11), %xmm2, %xmm2
	vmovsd	%xmm2, (%r12,%r11)
	addq	$8, %r11
	jmp	.Lp3_tail
.Lp3_done:

	# ---------- Phase 4: w[i] += alpha * sum_j(A[i*n+j]*x[j]) ----------
	vmovsd	-8(%rsp), %xmm0		# reload scalar alpha
	movq	%rsi, %rdi		# rdi = &A[0][0]
	xorl	%r10d, %r10d		# i = 0
.Lp4_outer:
	cmpq	%r13, %r10
	jge	.Lp4_done
	vxorpd	%ymm4, %ymm4, %ymm4	# ymm4 = 4-lane accumulator (all zero)
	xorl	%r11d, %r11d		# j byte offset = 0
.Lp4_vec:
	cmpq	%rax, %r11
	jge	.Lp4_hsum
	# use ymm2/ymm3 only: keeps xmm0 (alpha) alive for the scalar tail
	vmovupd	(%rdi,%r11), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm14, %ymm2, %ymm2	# alpha*A
	vmovupd	(%r12,%r11), %ymm3	# x[j..j+3]
	vmulpd	%ymm3, %ymm2, %ymm2	# (alpha*A)*x[j]  (C order per element)
	vaddpd	%ymm2, %ymm4, %ymm4
	addq	$32, %r11
	jmp	.Lp4_vec
.Lp4_hsum:
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4	# fold high 128 into low 128
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	# xmm4[0] = lane total (0 if vector loop never ran)
.Lp4_tail:
	cmpq	%rbp, %r11
	jge	.Lp4_wb
	vmovsd	(%rdi,%r11), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha*A
	vmulsd	(%r12,%r11), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	addq	$8, %r11
	jmp	.Lp4_tail
.Lp4_wb:
	vmovsd	(%rbx,%r10,8), %xmm2	# w[i]
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%r10,8)
	incq	%r10
	addq	%rbp, %rdi		# next row of A
	jmp	.Lp4_outer
.Lp4_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
