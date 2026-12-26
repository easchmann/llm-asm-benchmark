	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$144, %rsp

	# ---- spill arguments -----------------------------------------------
	movq	%rdi, -48(%rbp)		# ni
	movq	%rsi, -56(%rbp)		# nj
	movq	%rdx, -64(%rbp)		# nk
	movq	%rcx, -72(%rbp)		# nl
	movq	%r8, -80(%rbp)		# tmp
	movq	%r9, -88(%rbp)		# A
	movq	16(%rbp), %rax		# B
	movq	%rax, -96(%rbp)
	movq	24(%rbp), %rax		# C
	movq	%rax, -104(%rbp)
	movq	32(%rbp), %rax		# D
	movq	%rax, -112(%rbp)
	vmovsd	%xmm0, -168(%rbp)	# alpha  (xmm0 itself is kept)
	vmovsd	%xmm1, -176(%rbp)	# beta   (xmm1 itself is kept)

	# ---- strides / bounds ---------------------------------------------
	movq	-56(%rbp), %rax
	leaq	(,%rax,8), %rcx
	movq	%rcx, -120(%rbp)		# ST = 8*nj (B and tmp row stride)
	movq	%rax, %rcx
	andq	$-4, %rcx
	movq	%rcx, -144(%rbp)		# nj4
	movq	-64(%rbp), %rax
	leaq	(,%rax,8), %rcx
	movq	%rcx, -128(%rbp)		# SA = 8*nk (A row stride)
	movq	-72(%rbp), %rax
	leaq	(,%rax,8), %rcx
	movq	%rcx, -136(%rbp)		# SD = 8*nl (C and D row stride)
	movq	%rax, %rcx
	andq	$-4, %rcx
	movq	%rcx, -152(%rbp)		# nl4
	movq	-48(%rbp), %rax
	movq	%rax, %rcx
	andq	$-4, %rcx
	movq	%rcx, -160(%rbp)		# nr4

	vbroadcastsd -168(%rbp), %ymm15	# 4 x alpha
	vbroadcastsd -176(%rbp), %ymm14	# 4 x beta
	vxorpd	%ymm13, %ymm13, %ymm13	# 0.0

#######################################################################
# PHASE 1 : tmp = alpha * (A * B)
#   the k-loop accumulates A*B; alpha is applied when each tmp block is
#   finished, which reproduces exactly  tmp = alpha * sum_k A*B  .
#######################################################################
	xorq	%rdx, %rdx			# i0 = 0
.P1_block:
	cmpq	%rdx, -160(%rbp)		# nr4 - i0
	jle	.P1_tail_rows

	# tmp row pointers
	movq	%rdx, %rax
	imulq	-56(%rbp), %rax			# i0*nj
	movq	-80(%rbp), %rbx
	leaq	(%rbx,%rax,8), %rbx		# pT0
	movq	-120(%rbp), %r11			# ST
	leaq	(%rbx,%r11), %r12		# pT1
	leaq	(%r12,%r11), %r13		# pT2
	leaq	(%r13,%r11), %r14		# pT3

	# A row pointers
	movq	%rdx, %rax
	imulq	-64(%rbp), %rax			# i0*nk
	movq	-88(%rbp), %r15
	leaq	(%r15,%rax,8), %r15		# pA0
	movq	-128(%rbp), %r11			# SA
	leaq	(%r15,%r11), %r10		# pA1
	leaq	(%r10,%r11), %rdi		# pA2
	leaq	(%rdi,%r11), %rsi		# pA3

	# zero the four tmp rows
	xorq	%rax, %rax
.P1_zv:
	cmpq	%rax, -144(%rbp)		# nj4 - j
	jle	.P1_zs
	vmovupd	%ymm13, (%rbx,%rax,8)
	vmovupd	%ymm13, (%r12,%rax,8)
	vmovupd	%ymm13, (%r13,%rax,8)
	vmovupd	%ymm13, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.P1_zv
.P1_zs:
	cmpq	%rax, -56(%rbp)			# nj - j
	jle	.P1_k_init
	movq	$0, (%rbx,%rax,8)
	movq	$0, (%r12,%rax,8)
	movq	$0, (%r13,%rax,8)
	movq	$0, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.P1_zs

.P1_k_init:
	xorq	%r9, %r9			# k = 0
	movq	-96(%rbp), %r8			# pBk = B
.P1_k:
	cmpq	%r9, -64(%rbp)			# nk - k
	jle	.P1_scale

	vbroadcastsd (%r15,%r9,8), %ymm8	# A(i0+0,k)
	vbroadcastsd (%r10,%r9,8), %ymm9	# A(i0+1,k)
	vbroadcastsd (%rdi,%r9,8), %ymm10	# A(i0+2,k)
	vbroadcastsd (%rsi,%r9,8), %ymm11	# A(i0+3,k)

	xorq	%rax, %rax			# j = 0
.P1_jv:
	cmpq	%rax, -144(%rbp)		# nj4 - j
	jle	.P1_js
	vmovupd	(%r8,%rax,8), %ymm12		# B(k, j:j+3)

	vmovupd	(%rbx,%rax,8), %ymm7
	vmulpd	%ymm12, %ymm8, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%rbx,%rax,8)

	vmovupd	(%r12,%rax,8), %ymm7
	vmulpd	%ymm12, %ymm9, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%r12,%rax,8)

	vmovupd	(%r13,%rax,8), %ymm7
	vmulpd	%ymm12, %ymm10, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%r13,%rax,8)

	vmovupd	(%r14,%rax,8), %ymm7
	vmulpd	%ymm12, %ymm11, %ymm6
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.P1_jv

.P1_js:
	cmpq	%rax, -56(%rbp)			# nj - j
	jle	.P1_k_next
	vmovsd	(%r8,%rax,8), %xmm6		# B(k,j)

	vmovsd	(%rbx,%rax,8), %xmm7
	vmulsd	%xmm8, %xmm6, %xmm12
	vaddsd	%xmm12, %xmm7, %xmm7
	vmovsd	%xmm7, (%rbx,%rax,8)

	vmovsd	(%r12,%rax,8), %xmm7
	vmulsd	%xmm9, %xmm6, %xmm12
	vaddsd	%xmm12, %xmm7, %xmm7
	vmovsd	%xmm7, (%r12,%rax,8)

	vmovsd	(%r13,%rax,8), %xmm7
	vmulsd	%xmm10, %xmm6, %xmm12
	vaddsd	%xmm12, %xmm7, %xmm7
	vmovsd	%xmm7, (%r13,%rax,8)

	vmovsd	(%r14,%rax,8), %xmm7
	vmulsd	%xmm11, %xmm6, %xmm12
	vaddsd	%xmm12, %xmm7, %xmm7
	vmovsd	%xmm7, (%r14,%rax,8)

	addq	$1, %rax
	jmp	.P1_js

.P1_k_next:
	addq	$1, %r9
	movq	-120(%rbp), %rax
	addq	%rax, %r8			# pBk += ST
	jmp	.P1_k

	# tmp <- alpha * tmp  (4 rows)
.P1_scale:
	xorq	%rax, %rax
.P1_sv:
	cmpq	%rax, -144(%rbp)
	jle	.P1_ss
	vmovupd	(%rbx,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm7, %ymm7
	vmovupd	%ymm7, (%rbx,%rax,8)
	vmovupd	(%r12,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm7, %ymm7
	vmovupd	%ymm7, (%r12,%rax,8)
	vmovupd	(%r13,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm7, %ymm7
	vmovupd	%ymm7, (%r13,%rax,8)
	vmovupd	(%r14,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm7, %ymm7
	vmovupd	%ymm7, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.P1_sv
.P1_ss:
	cmpq	%rax, -56(%rbp)
	jle	.P1_block_next
	vmovsd	(%rbx,%rax,8), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, (%rbx,%rax,8)
	vmovsd	(%r12,%rax,8), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, (%r12,%rax,8)
	vmovsd	(%r13,%rax,8), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, (%r13,%rax,8)
	vmovsd	(%r14,%rax,8), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.P1_ss

.P1_block_next:
	addq	$4, %rdx
	jmp	.P1_block

	# ------- phase 1 : remaining rows (0..3) -------
.P1_tail_rows:
	movq	-160(%rbp), %rdx		# i = nr4
.P1_tr:
	cmpq	%rdx, -48(%rbp)			# ni - i
	jle	.P2_block_start

	movq	%rdx, %rax
	imulq	-56(%rbp), %rax
	movq	-80(%rbp), %rbx
	leaq	(%rbx,%rax,8), %rbx		# pT
	movq	%rdx, %rax
	imulq	-64(%rbp), %rax
	movq	-88(%rbp), %r15
	leaq	(%r15,%rax,8), %r15		# pA

	xorq	%rax, %rax
.P1_trzv:
	cmpq	%rax, -144(%rbp)
	jle	.P1_trzs
	vmovupd	%ymm13, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.P1_trzv
.P1_trzs:
	cmpq	%rax, -56(%rbp)
	jle	.P1_trk_init
	movq	$0, (%rbx,%rax,8)
	addq	$1, %rax
	jmp	.P1_trzs

.P1_trk_init:
	xorq	%r9, %r9
	movq	-96(%rbp), %r8
.P1_trk:
	cmpq	%r9, -64(%rbp)
	jle	.P1_trscale
	vbroadcastsd (%r15,%r9,8), %ymm8		# A(i,k)

	xorq	%rax, %rax
.P1_trj:
	cmpq	%rax, -144(%rbp)
	jle	.P1_trjs
	vmovupd	(%r8,%rax,8), %ymm12
	vmulpd	%ymm12, %ymm8, %ymm6
	vmovupd	(%rbx,%rax,8), %ymm7
	vaddpd	%ymm6, %ymm7, %ymm7
	vmovupd	%ymm7, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.P1_trj
.P1_trjs:
	cmpq	%rax, -56(%rbp)
	jle	.P1_trk_next
	vmovsd	(%r8,%rax,8), %xmm6
	vmulsd	%xmm8, %xmm6, %xmm12
	vmovsd	(%rbx,%rax,8), %xmm7
	vaddsd	%xmm12, %xmm7, %xmm7
	vmovsd	%xmm7, (%rbx,%rax,8)
	addq	$1, %rax
	jmp	.P1_trjs
.P1_trk_next:
	addq	$1, %r9
	movq	-120(%rbp), %rax
	addq	%rax, %r8
	jmp	.P1_trk

.P1_trscale:
	xorq	%rax, %rax
.P1_trsv:
	cmpq	%rax, -144(%rbp)
	jle	.P1_trss
	vmovupd	(%rbx,%rax,8), %ymm7
	vmulpd	%ymm15, %ymm7, %ymm7
	vmovupd	%ymm7, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.P1_trsv
.P1_trss:
	cmpq	%rax, -56(%rbp)
	jle	.P1_tr_next
	vmovsd	(%rbx,%rax,8), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, (%rbx,%rax,8)
	addq	$1, %rax
	jmp	.P1_trss

.P1_tr_next:
	addq	$1, %rdx
	jmp	.P1_tr

#######################################################################
# PHASE 2 : D = tmp * C + beta * D
#######################################################################
.P2_block_start:
	xorq	%rdx, %rdx			# i0 = 0
.P2_block:
	cmpq	%rdx, -160(%rbp)		# nr4 - i0
	jle	.P2_tail_rows

	movq	%rdx, %rax
	imulq	-56(%rbp), %rax
	movq	-80(%rbp), %rbx
	leaq	(%rbx,%rax,8), %rbx		# pT0
	movq	-120(%rbp), %r11
	leaq	(%rbx,%r11), %r12		# pT1
	leaq	(%r12,%r11), %r13		# pT2
	leaq	(%r13,%r11), %r14		# pT3

	movq	%rdx, %rax
	imulq	-72(%rbp), %rax
	movq	-112(%rbp), %r15
	leaq	(%r15,%rax,8), %r15		# pD0
	movq	-136(%rbp), %r8			# SD = 8*nl
	leaq	(%r15,%r8), %r10		# pD1
	leaq	(%r10,%r8), %rdi		# pD2
	leaq	(%rdi,%r8), %rsi		# pD3

	xorq	%rcx, %rcx			# l = 0
.P2_lv:
	cmpq	%rcx, -152(%rbp)		# nl4 - l
	jle	.P2_lt

	vmovupd	(%r15,%rcx,8), %ymm2
	vmulpd	%ymm14, %ymm2, %ymm2		# acc0 = beta*D
	vmovupd	(%r10,%rcx,8), %ymm3
	vmulpd	%ymm14, %ymm3, %ymm3
	vmovupd	(%rdi,%rcx,8), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4
	vmovupd	(%rsi,%rcx,8), %ymm5
	vmulpd	%ymm14, %ymm5, %ymm5

	movq	-104(%rbp), %rax
	leaq	(%rax,%rcx,8), %rax		# pC = C + 8*l
	xorq	%r9, %r9			# j = 0
.P2_lj:
	cmpq	%r9, -56(%rbp)			# nj - j
	jle	.P2_ls
	vmovupd	(%rax), %ymm6			# C(j, l:l+3)

	vbroadcastsd (%rbx,%r9,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2

	vbroadcastsd (%r12,%r9,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3

	vbroadcastsd (%r13,%r9,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4

	vbroadcastsd (%r14,%r9,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm8
	vaddpd	%ymm8, %ymm5, %ymm5

	addq	$1, %r9
	addq	%r8, %rax			# pC += 8*nl
	jmp	.P2_lj

.P2_ls:
	vmovupd	%ymm2, (%r15,%rcx,8)
	vmovupd	%ymm3, (%r10,%rcx,8)
	vmovupd	%ymm4, (%rdi,%rcx,8)
	vmovupd	%ymm5, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.P2_lv

	# ------- phase 2 : remaining columns -------
.P2_lt:
.P2_lt_loop:
	cmpq	%rcx, -72(%rbp)			# nl - l
	jle	.P2_block_next

	vmovsd	(%r15,%rcx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r10,%rcx,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%rdi,%rcx,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	(%rsi,%rcx,8), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5

	movq	-104(%rbp), %rax
	leaq	(%rax,%rcx,8), %rax
	xorq	%r9, %r9
.P2_ltj:
	cmpq	%r9, -56(%rbp)
	jle	.P2_lts
	vmovsd	(%rax), %xmm6			# C(j,l)

	vmovsd	(%rbx,%r9,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm2, %xmm2

	vmovsd	(%r12,%r9,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm3, %xmm3

	vmovsd	(%r13,%r9,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4

	vmovsd	(%r14,%r9,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm5, %xmm5

	addq	$1, %r9
	addq	%r8, %rax
	jmp	.P2_ltj

.P2_lts:
	vmovsd	%xmm2, (%r15,%rcx,8)
	vmovsd	%xmm3, (%r10,%rcx,8)
	vmovsd	%xmm4, (%rdi,%rcx,8)
	vmovsd	%xmm5, (%rsi,%rcx,8)
	addq	$1, %rcx
	jmp	.P2_lt_loop

.P2_block_next:
	addq	$4, %rdx
	jmp	.P2_block

	# ------- phase 2 : remaining rows (0..3) -------
.P2_tail_rows:
	movq	-160(%rbp), %rdx
.P2_tr:
	cmpq	%rdx, -48(%rbp)			# ni - i
	jle	.Ldone

	movq	%rdx, %rax
	imulq	-56(%rbp), %rax
	movq	-80(%rbp), %rbx
	leaq	(%rbx,%rax,8), %rbx		# pT
	movq	%rdx, %rax
	imulq	-72(%rbp), %rax
	movq	-112(%rbp), %r15
	leaq	(%r15,%rax,8), %r15		# pD
	movq	-136(%rbp), %r8			# 8*nl

	xorq	%rcx, %rcx
.P2_trlv:
	cmpq	%rcx, -152(%rbp)
	jle	.P2_trlt
	vmovupd	(%r15,%rcx,8), %ymm2
	vmulpd	%ymm14, %ymm2, %ymm2

	movq	-104(%rbp), %rax
	leaq	(%rax,%rcx,8), %rax
	xorq	%r9, %r9
.P2_trlj:
	cmpq	%r9, -56(%rbp)
	jle	.P2_trls
	vmovupd	(%rax), %ymm6
	vbroadcastsd (%rbx,%r9,8), %ymm7
	vmulpd	%ymm6, %ymm7, %ymm8
	vaddpd	%ymm8, %ymm2, %ymm2
	addq	$1, %r9
	addq	%r8, %rax
	jmp	.P2_trlj
.P2_trls:
	vmovupd	%ymm2, (%r15,%rcx,8)
	addq	$4, %rcx
	jmp	.P2_trlv

.P2_trlt:
.P2_trlt_loop:
	cmpq	%rcx, -72(%rbp)
	jle	.P2_tr_next
	vmovsd	(%r15,%rcx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2

	movq	-104(%rbp), %rax
	leaq	(%rax,%rcx,8), %rax
	xorq	%r9, %r9
.P2_trltj:
	cmpq	%r9, -56(%rbp)
	jle	.P2_trlts
	vmovsd	(%rax), %xmm6
	vmovsd	(%rbx,%r9,8), %xmm7
	vmulsd	%xmm6, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm2, %xmm2
	addq	$1, %r9
	addq	%r8, %rax
	jmp	.P2_trltj
.P2_trlts:
	vmovsd	%xmm2, (%r15,%rcx,8)
	addq	$1, %rcx
	jmp	.P2_trlt_loop

.P2_tr_next:
	addq	$1, %rdx
	jmp	.P2_tr

.Ldone:
	addq	$144, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
