# mm3: three chained matrix multiplies
#
#   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
#   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
#   G = E * F   (ni x nj) * (nj x nl) -> ni x nl
#
# All matrices row-major, tightly packed.  Loop order is i,k,j with the
# inner j loop vectorised 4 doubles at a time (AVX, 256 bit) plus a scalar
# tail of at most 3 columns (so nothing is ever accessed past a row end).
#
# SysV arguments:  rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#     8(%rsp)=A  16(%rsp)=B  24(%rsp)=F  32(%rsp)=C  40(%rsp)=D  48(%rsp)=G
#
# After  push %rbp ; mov %rsp,%rbp  the stack args sit at
#     16(%rbp)=A  24(%rbp)=B  32(%rbp)=F  40(%rbp)=C  48(%rbp)=D  56(%rbp)=G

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
	subq	$8, %rsp

	movq	%r9, (%rsp)		# spill E base (needed again in phase 3)

	movq	%rdi, %r14		# r14 = ni
	movq	%rsi, %r12		# r12 = nj
	movq	%rdx, %r15		# r15 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8,  %rbx		# rbx = nm

	vxorpd	%ymm3, %ymm3, %ymm3	# constant 0.0 (row zeroing)

	# ================================================================
	# Phase 1 :  E = A * B
	#   rows = ni (r14), inner = nk (r15), ncols = nj (r12)
	#   A left (16(%rbp)), B right (24(%rbp)), out = E (spill)
	#   row stride of output / B = 8*nj
	# ================================================================
	movq	16(%rbp), %rax		# rax  = rL   = A
	movq	24(%rbp), %r11		# r11  = rRb  = B
	movq	(%rsp), %rdi		# rdi  = rOut = E
	movq	%r14, %rsi		# i counter = ni

.L1_i:
	movq	%r11, %rcx		# rR = start of B

	# ---- zero output row E[i][0..nj-1] ----
	movq	%r12, %r8
	shrq	$2, %r8			# jc = nj >> 2
	xorl	%r9d, %r9d		# joff = 0
	testq	%r8, %r8
	je	.L1_ztail
.L1_zvec:
	vmovupd	%ymm3, (%rdi,%r9)
	addq	$32, %r9
	decq	%r8
	jne	.L1_zvec
.L1_ztail:
	movq	%r12, %r10
	andq	$3, %r10		# tail = nj & 3
	je	.L1_zdone
.L1_zs:
	vmovsd	%xmm3, (%rdi,%r9)
	addq	$8, %r9
	decq	%r10
	jne	.L1_zs
.L1_zdone:

	movq	%r15, %rdx		# k counter = nk

.L1_k:
	vbroadcastsd	(%rax), %ymm0	# ymm0 <- broadcast(L[i][k])

	movq	%r12, %r8
	shrq	$2, %r8
	xorl	%r9d, %r9d
	testq	%r8, %r8
	je	.L1_atail
.L1_avec:
	vmovupd	(%rcx,%r9), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdi,%r9), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%r9)
	addq	$32, %r9
	decq	%r8
	jne	.L1_avec
.L1_atail:
	movq	%r12, %r10
	andq	$3, %r10
	je	.L1_anext
.L1_as:
	vmovsd	(%rcx,%r9), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdi,%r9), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%r9)
	addq	$8, %r9
	decq	%r10
	jne	.L1_as
.L1_anext:
	addq	$8, %rax		# A element step
	leaq	(%rcx,%r12,8), %rcx	# next row of B (stride 8*nj)
	decq	%rdx
	jne	.L1_k

	leaq	(%rdi,%r12,8), %rdi	# next row of E (stride 8*nj)
	decq	%rsi
	jne	.L1_i

	# ================================================================
	# Phase 2 :  F = C * D
	#   rows = nj (r12), inner = nm (rbx), ncols = nl (r13)
	#   C left (40(%rbp)), D right (48(%rbp)), out = F (32(%rbp))
	#   row stride of output / D = 8*nl
	# ================================================================
	movq	40(%rbp), %rax		# rax  = rL   = C
	movq	48(%rbp), %r11		# r11  = rRb  = D
	movq	32(%rbp), %rdi		# rdi  = rOut = F
	movq	%r12, %rsi		# i counter = nj

.L2_i:
	movq	%r11, %rcx

	# ---- zero row F[i][0..nl-1] ----
	movq	%r13, %r8
	shrq	$2, %r8
	xorl	%r9d, %r9d
	testq	%r8, %r8
	je	.L2_ztail
.L2_zvec:
	vmovupd	%ymm3, (%rdi,%r9)
	addq	$32, %r9
	decq	%r8
	jne	.L2_zvec
.L2_ztail:
	movq	%r13, %r10
	andq	$3, %r10
	je	.L2_zdone
.L2_zs:
	vmovsd	%xmm3, (%rdi,%r9)
	addq	$8, %r9
	decq	%r10
	jne	.L2_zs
.L2_zdone:

	movq	%rbx, %rdx		# k counter = nm

.L2_k:
	vbroadcastsd	(%rax), %ymm0

	movq	%r13, %r8
	shrq	$2, %r8
	xorl	%r9d, %r9d
	testq	%r8, %r8
	je	.L2_atail
.L2_avec:
	vmovupd	(%rcx,%r9), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdi,%r9), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%r9)
	addq	$32, %r9
	decq	%r8
	jne	.L2_avec
.L2_atail:
	movq	%r13, %r10
	andq	$3, %r10
	je	.L2_anext
.L2_as:
	vmovsd	(%rcx,%r9), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdi,%r9), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%r9)
	addq	$8, %r9
	decq	%r10
	jne	.L2_as
.L2_anext:
	addq	$8, %rax		# C element step
	leaq	(%rcx,%r13,8), %rcx	# next row of D (stride 8*nl)
	decq	%rdx
	jne	.L2_k

	leaq	(%rdi,%r13,8), %rdi	# next row of F (stride 8*nl)
	decq	%rsi
	jne	.L2_i

	# ================================================================
	# Phase 3 :  G = E * F
	#   rows = ni (r14), inner = nj (r12), ncols = nl (r13)
	#   E left (spill), F right (32(%rbp)), out = G (56(%rbp))
	#   row stride of output / F = 8*nl ; E row length = nj
	# ================================================================
	movq	(%rsp), %rax		# rax  = rL   = E
	movq	32(%rbp), %r11		# r11  = rRb  = F
	movq	56(%rbp), %rdi		# rdi  = rOut = G
	movq	%r14, %rsi		# i counter = ni

.L3_i:
	movq	%r11, %rcx

	# ---- zero row G[i][0..nl-1] ----
	movq	%r13, %r8
	shrq	$2, %r8
	xorl	%r9d, %r9d
	testq	%r8, %r8
	je	.L3_ztail
.L3_zvec:
	vmovupd	%ymm3, (%rdi,%r9)
	addq	$32, %r9
	decq	%r8
	jne	.L3_zvec
.L3_ztail:
	movq	%r13, %r10
	andq	$3, %r10
	je	.L3_zdone
.L3_zs:
	vmovsd	%xmm3, (%rdi,%r9)
	addq	$8, %r9
	decq	%r10
	jne	.L3_zs
.L3_zdone:

	movq	%r12, %rdx		# k counter = nj

.L3_k:
	vbroadcastsd	(%rax), %ymm0

	movq	%r13, %r8
	shrq	$2, %r8
	xorl	%r9d, %r9d
	testq	%r8, %r8
	je	.L3_atail
.L3_avec:
	vmovupd	(%rcx,%r9), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdi,%r9), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%r9)
	addq	$32, %r9
	decq	%r8
	jne	.L3_avec
.L3_atail:
	movq	%r13, %r10
	andq	$3, %r10
	je	.L3_anext
.L3_as:
	vmovsd	(%rcx,%r9), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdi,%r9), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%r9)
	addq	$8, %r9
	decq	%r10
	jne	.L3_as
.L3_anext:
	addq	$8, %rax		# E element step (row length nj)
	leaq	(%rcx,%r13,8), %rcx	# next row of F (stride 8*nl)
	decq	%rdx
	jne	.L3_k

	leaq	(%rdi,%r13,8), %rdi	# next row of G (stride 8*nl)
	decq	%rsi
	jne	.L3_i

	# ---------------- epilogue ----------------
	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
