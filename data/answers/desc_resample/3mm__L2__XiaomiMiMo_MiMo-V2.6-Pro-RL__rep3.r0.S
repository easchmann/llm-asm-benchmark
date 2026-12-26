#  -----------------------------------------------------------------------
#  mm3:  G = (A*B) * (C*D)
#
#  A : ni x nk      B : nk x nj      E : ni x nj   (scratch, = A*B)
#  C : nj x nm      D : nm x nl      F : nj x nl   (scratch, = C*D)
#  G : ni x nl                             (output = E*F)
#
#  All matrices are stored row-major; a matrix with c columns has the
#  element (i,j) at index i*c + j.
#
#  Stage 1 : E = A*B      (outer i, inner k, vector over j)
#  Stage 2 : F = C*D      (outer j, inner m, vector over l)
#  Stage 3 : G = E*F      (outer i, inner j, vector over l)
#
#  Every output element is accumulated over the inner (contraction)
#  index in increasing order, exactly like a plain C triple loop, and
#  no FMA is used, so the rounding is identical to the naive computation.
#
#  8-column (two ymm accumulators) blocks are used so that the two
#  independent accumulation chains keep the FMA ports busy; a 4-column
#  block and a scalar tail take care of the remaining columns.
#
#  GNU assembler, AT&T syntax, x86-64 System V ABI.
#  -----------------------------------------------------------------------

	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	# ---- stash the incoming arguments ------------------------------
	# register arguments
	movq	%rdi,  (%rsp)		# [0]  ni
	movq	%rsi,  8(%rsp)		# [8]  nj
	movq	%rdx, 16(%rsp)		# [16] nk
	movq	%rcx, 24(%rsp)		# [24] nl
	movq	%r8,  32(%rsp)		# [32] nm
	movq	%r9,  40(%rsp)		# [40] E
	# stack arguments (return address at 8(%rbp), first arg at 16(%rbp))
	movq	16(%rbp), %rax
	movq	%rax, 48(%rsp)		# [48] A
	movq	24(%rbp), %rax
	movq	%rax, 56(%rsp)		# [56] B
	movq	32(%rbp), %rax
	movq	%rax, 64(%rsp)		# [64] F
	movq	40(%rbp), %rax
	movq	%rax, 72(%rsp)		# [72] C
	movq	48(%rbp), %rax
	movq	%rax, 80(%rsp)		# [80] D
	movq	56(%rbp), %rax
	movq	%rax, 88(%rsp)		# [88] G

	# =====================================================================
	#  Stage 1 :  E = A * B
	#     A : ni x nk,  B : nk x nj,  E : ni x nj
	# =====================================================================
	movq	40(%rsp), %r12		# r12 = E   (output base)
	movq	 (%rsp),  %r13		# r13 = ni  (outer limit M)
	movq	16(%rsp), %r14		# r14 = nk  (inner limit K)
	movq	 8(%rsp), %r15		# r15 = nj  (vector limit N)
	movq	48(%rsp), %rbx		# rbx = A   (left operand)
	movq	56(%rsp), %r10		# r10 = B   (right operand)
	movq	%r15, %rsi
	salq	$3, %rsi		# rsi = nj*8 = stride of a B row

	xorq	%r8, %r8		# i = 0
.L1_i:
	movq	%r8, %rdi
	imulq	%r14, %rdi		# i*nk
	leaq	(%rbx,%rdi,8), %rdi	# rdi = a_row = A + i*nk
	movq	%r8, %rax
	imulq	%r15, %rax		# i*nj
	leaq	(%r12,%rax,8), %r11	# r11 = e_row = E + i*nj

	xorq	%rdx, %rdx		# j = 0

	# ---- 8 columns per pass (two ymm accumulators) --------------------
.L1_8:
	leaq	8(%rdx), %rax
	cmpq	%r15, %rax
	ja	.L1_4			# fewer than 8 columns left

	vxorpd	%ymm0, %ymm0, %ymm0	# acc0
	vxorpd	%ymm3, %ymm3, %ymm3	# acc1
	movq	%rdi, %r9		# a_row walk
	xorq	%rcx, %rcx		# k = 0
	leaq	(%r10,%rdx,8), %rax	# bp = B + j
.L1_k8:
	vbroadcastsd (%r9), %ymm1	# A[i][k]
	vmovupd	(%rax), %ymm2		# B[k][j .. j+3]
	vmovupd	32(%rax), %ymm4		# B[k][j+4 .. j+7]
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	%rsi, %rax		# next row of B
	addq	$8, %r9			# next A[i][k]
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L1_k8

	vmovupd	%ymm0, (%r11,%rdx,8)
	vmovupd	%ymm3, 32(%r11,%rdx,8)
	addq	$8, %rdx
	jmp	.L1_8

	# ---- 4 columns per pass -----------------------------------------
.L1_4:
	leaq	4(%rdx), %rax
	cmpq	%r15, %rax
	ja	.L1_scal		# fewer than 4 columns left

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L1_k4:
	vbroadcastsd (%r9), %ymm1
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L1_k4

	vmovupd	%ymm0, (%r11,%rdx,8)
	addq	$4, %rdx
	jmp	.L1_4

	# ---- scalar tail (1..3 leftover columns) -------------------------
.L1_scal:
	cmpq	%r15, %rdx
	jae	.L1_next_i
	xorpd	%xmm0, %xmm0
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L1_ks:
	movsd	(%rax), %xmm1
	mulsd	(%r9), %xmm1
	addsd	%xmm1, %xmm0
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L1_ks
	movsd	%xmm0, (%r11,%rdx,8)
	incq	%rdx
	jmp	.L1_scal

.L1_next_i:
	incq	%r8
	cmpq	%r13, %r8
	jb	.L1_i

	# =====================================================================
	#  Stage 2 :  F = C * D
	#     C : nj x nm,  D : nm x nl,  F : nj x nl
	# =====================================================================
	movq	64(%rsp), %r12		# r12 = F   (output base)
	movq	 8(%rsp), %r13		# r13 = nj  (outer limit M)
	movq	32(%rsp), %r14		# r14 = nm  (inner limit K)
	movq	24(%rsp), %r15		# r15 = nl  (vector limit N)
	movq	72(%rsp), %rbx		# rbx = C   (left operand)
	movq	80(%rsp), %r10		# r10 = D   (right operand)
	movq	%r15, %rsi
	salq	$3, %rsi		# rsi = nl*8 = stride of a D row

	xorq	%r8, %r8		# i = 0
.L2_i:
	movq	%r8, %rdi
	imulq	%r14, %rdi		# i*nm
	leaq	(%rbx,%rdi,8), %rdi	# rdi = c_row = C + i*nm
	movq	%r8, %rax
	imulq	%r15, %rax		# i*nl
	leaq	(%r12,%rax,8), %r11	# r11 = f_row = F + i*nl

	xorq	%rdx, %rdx		# j = 0

.L2_8:
	leaq	8(%rdx), %rax
	cmpq	%r15, %rax
	ja	.L2_4

	vxorpd	%ymm0, %ymm0, %ymm0	# acc0
	vxorpd	%ymm3, %ymm3, %ymm3	# acc1
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L2_k8:
	vbroadcastsd (%r9), %ymm1	# C[i][k]
	vmovupd	(%rax), %ymm2
	vmovupd	32(%rax), %ymm4
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L2_k8

	vmovupd	%ymm0, (%r11,%rdx,8)
	vmovupd	%ymm3, 32(%r11,%rdx,8)
	addq	$8, %rdx
	jmp	.L2_8

.L2_4:
	leaq	4(%rdx), %rax
	cmpq	%r15, %rax
	ja	.L2_scal

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L2_k4:
	vbroadcastsd (%r9), %ymm1
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L2_k4

	vmovupd	%ymm0, (%r11,%rdx,8)
	addq	$4, %rdx
	jmp	.L2_4

.L2_scal:
	cmpq	%r15, %rdx
	jae	.L2_next_i
	xorpd	%xmm0, %xmm0
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L2_ks:
	movsd	(%rax), %xmm1
	mulsd	(%r9), %xmm1
	addsd	%xmm1, %xmm0
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L2_ks
	movsd	%xmm0, (%r11,%rdx,8)
	incq	%rdx
	jmp	.L2_scal

.L2_next_i:
	incq	%r8
	cmpq	%r13, %r8
	jb	.L2_i

	# =====================================================================
	#  Stage 3 :  G = E * F
	#     E : ni x nj,  F : nj x nl,  G : ni x nl
	# =====================================================================
	movq	88(%rsp), %r12		# r12 = G   (output base)
	movq	 (%rsp),  %r13		# r13 = ni  (outer limit M)
	movq	 8(%rsp), %r14		# r14 = nj  (inner limit K)
	movq	24(%rsp), %r15		# r15 = nl  (vector limit N)
	movq	40(%rsp), %rbx		# rbx = E   (left operand)
	movq	64(%rsp), %r10		# r10 = F   (right operand)
	movq	%r15, %rsi
	salq	$3, %rsi		# rsi = nl*8 = stride of a F row

	xorq	%r8, %r8		# i = 0
.L3_i:
	movq	%r8, %rdi
	imulq	%r14, %rdi		# i*nj
	leaq	(%rbx,%rdi,8), %rdi	# rdi = e_row = E + i*nj
	movq	%r8, %rax
	imulq	%r15, %rax		# i*nl
	leaq	(%r12,%rax,8), %r11	# r11 = g_row = G + i*nl

	xorq	%rdx, %rdx		# j = 0

.L3_8:
	leaq	8(%rdx), %rax
	cmpq	%r15, %rax
	ja	.L3_4

	vxorpd	%ymm0, %ymm0, %ymm0	# acc0
	vxorpd	%ymm3, %ymm3, %ymm3	# acc1
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L3_k8:
	vbroadcastsd (%r9), %ymm1	# E[i][k]
	vmovupd	(%rax), %ymm2
	vmovupd	32(%rax), %ymm4
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm3, %ymm3
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L3_k8

	vmovupd	%ymm0, (%r11,%rdx,8)
	vmovupd	%ymm3, 32(%r11,%rdx,8)
	addq	$8, %rdx
	jmp	.L3_8

.L3_4:
	leaq	4(%rdx), %rax
	cmpq	%r15, %rax
	ja	.L3_scal

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L3_k4:
	vbroadcastsd (%r9), %ymm1
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L3_k4

	vmovupd	%ymm0, (%r11,%rdx,8)
	addq	$4, %rdx
	jmp	.L3_4

.L3_scal:
	cmpq	%r15, %rdx
	jae	.L3_next_i
	xorpd	%xmm0, %xmm0
	movq	%rdi, %r9
	xorq	%rcx, %rcx
	leaq	(%r10,%rdx,8), %rax
.L3_ks:
	movsd	(%rax), %xmm1
	mulsd	(%r9), %xmm1
	addsd	%xmm1, %xmm0
	addq	%rsi, %rax
	addq	$8, %r9
	incq	%rcx
	cmpq	%r14, %rcx
	jb	.L3_ks
	movsd	%xmm0, (%r11,%rdx,8)
	incq	%rdx
	jmp	.L3_scal

.L3_next_i:
	incq	%r8
	cmpq	%r13, %r8
	jb	.L3_i

	# ---- epilogue ----------------------------------------------------
	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
