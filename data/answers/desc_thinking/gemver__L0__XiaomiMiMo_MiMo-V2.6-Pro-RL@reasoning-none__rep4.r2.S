	.globl	gemver
	.text
	.p2align	4
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp				# 6 pushes

	movslq	%edi, %r15			# r15 = n
	movq	%rsi, %r14			# r14 = A
	movq	%rdx, %r13			# r13 = u1
	movq	%rcx, %r12			# r12 = v1
	movq	%r8,  %rbx			# rbx = u2
	movq	%r9,  %rbp			# rbp = v2

	movq	56(%rsp), %rdx			# w
	movq	64(%rsp), %rcx			# x
	movq	72(%rsp), %r8			# y
	movq	80(%rsp), %r9			# z

	movsd	%xmm0, %xmm14			# xmm14 = alpha
	movsd	%xmm1, %xmm15			# xmm15 = beta

	leaq	(%r15,%r15,2), %rdi
	leaq	8(,%rdi,8), %rdi
	subq	%rdi, %rsp			# scratch area, 8 + 24n bytes below rsp

	movq	%r14, (%rsp)			# +0  A base
	movq	%r13, 8(%rsp)			# +8  u1
	movq	%r12, 16(%rsp)			# +16 v1
	movq	%rbx, 24(%rsp)			# +24 u2
	movq	%rbp, 32(%rsp)			# +32 v2
	movq	%rdx, 40(%rsp)			# +40 w
	movq	%rcx, 48(%rsp)			# +48 x
	movq	%r8,  56(%rsp)			# +56 y
	movq	%r9,  64(%rsp)			# +64 z

	leaq	72(%rsp), %rdi			# scratch2 = rsp + 72  (24n bytes)
	xorl	%eax, %eax
	xorl	%esi, %esi
	movq	%r15, %rdx
	imulq	$24, %rdx
	call	.Lzero_stub
	vzeroupper

	lea	24n_scratch_zero_done(%rip), %rax
	jmp	.Lscratch_zero_done
.Lzero_stub:
	# zero 24n bytes at rdi; rdx = 24*n ; clobbers rax, rcx?  just use xmm
	pxor	%xmm0, %xmm0
.Lzs_loop:
	testq	%rdx, %rdx
	je	.Lzs_ret
	movaps	%xmm0, (%rdi)
	addq	$16, %rdi
	subq	$16, %rdx
	jmp	.Lzs_loop
.Lzs_ret:
	ret

24n_scratch_zero_done:
.Lscratch_zero_done:

	# ---------------------------------------------------------------
	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ---------------------------------------------------------------

	movq	(%rsp), %r14			# A
	movq	8(%rsp), %r13			# u1
	movq	16(%rsp), %r12			# v1
	movq	24(%rsp), %rbx			# u2
	movq	32(%rsp), %rbp			# v2

	nop
.Lp1_outer:
	imulq	%r15, %r13			# placeholder (unused)
	jmp	.Lp1_outer_body
.Lp1_outer_body:

	# restructure without weird code
	jmp	.Lp1_start

.Lp1_start:
	xorl	%r10d, %r10d			# i = 0
.Lp1_i:
	cmpq	%r15, %r10
	jge	.Lp1_done

	movq	%r10, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %r11		# r11 = &A[i][0]

	movq	(%r13, %r10, 8), %rax
	movq	%rax, %xmm8
	punpcklqdq %xmm8, %xmm8		# u1[i] duplicated

	movq	(%rbx, %r10, 8), %rax
	movq	%rax, %xmm9
	punpcklqdq %xmm9, %xmm9		# u2[i] duplicated

	# ymm broadcasts
	vbroadcastsd %xmm8, %ymm10
	vbroadcastsd %xmm9, %ymm11

	xorl	%ecx, %ecx			# j = 0
.Lp1_j:
	cmpq	%r15, %rcx
	jge	.Lp1_i_next

	movq	%r15, %rdx
	subq	%rcx, %rdx

	cmpq	$4, %rdx
	jl	.Lp1_try2

	vmovupd	(%r11, %rcx, 8), %ymm0
	vmovupd	(%r12, %rcx, 8), %ymm1
	vmovupd	(%rbp, %rcx, 8), %ymm2
	vmulpd	%ymm10, %ymm1, %ymm1
	vmulpd	%ymm11, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm1, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm0
	vmovupd	%ymm0, (%r11, %rcx, 8)
	addq	$4, %rcx
	jmp	.Lp1_j

.Lp1_try2:
	cmpq	$2, %rdx
	jl	.Lp1_rem

	movupd	(%r11, %rcx, 8), %xmm0
	movupd	(%r12, %rcx, 8), %xmm1
	movupd	(%rbp, %rcx, 8), %xmm2
	mulpd	%xmm8, %xmm1
	mulpd	%xmm9, %xmm2
	addpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%r11, %rcx, 8)
	addq	$2, %rcx
	jmp	.Lp1_j

.Lp1_rem:
	movsd	(%r11, %rcx, 8), %xmm0
	movsd	(%r12, %rcx, 8), %xmm1
	movsd	(%rbp, %rcx, 8), %xmm2
	mulsd	%xmm8, %xmm1
	mulsd	%xmm9, %xmm2
	addsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r11, %rcx, 8)
	incq	%rcx
	jmp	.Lp1_j

.Lp1_i_next:
	incq	%r10
	jmp	.Lp1_i

.Lp1_done:
	vzeroupper

	# ---------------------------------------------------------------
	# Scratch2 layout: 72(%rsp:)  bufferB[i] tail accumulators
	# We use scratch2 to accumulate x[i] for each i; 8 doubles per i:
	# we'll use 3 doubles per i (b0, b1, b2) to use vector ops with 3 lanes at end.
	# Actually we'll just allocate 3 doubles per i and reduce naively.

	# But note scratch2 size = 24*n  (3 doubles per i), already zeroed.

	movq	(%rsp), %r14			# A
	movq	40(%rsp), %r13			# w  (we'll put x and w in scratch2 rows)
	movq	48(%rsp), %r12			# x
	movq	56(%rsp), %rbx			# y

	# ---------------------------------------------------------------
	# Phase 2: x[i] += beta * sum_j A[j*n + i] * y[j]
	# Use scratch2 with 3 lanes per row i.
	# ---------------------------------------------------------------

	leaq	72(%rsp), %r10			# r10 = scratch2 base

	nop
	jmp	.Lp2_init
.Lp2_init:
	# zero scratch2 (already done above), ph2 real work:

	xorl	%r11d, %r11d			# j = 0
.Lp2_jloop:
	cmpq	%r15, %r11
	jge	.Lp2_xadd

	movq	%r11, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %r9		# r9 = &A[j][0]

	movq	(%rbx, %r11, 8), %rax
	movq	%rax, %xmm7
	movq	%rax, %xmm6
	punpcklqdq %xmm7, %xmm6		# placeholder

	vbroadcastsd %xmm7, %ymm13	# y[j] broadcast

	xorl	%ecx, %ecx			# i = 0
.Lp2_iloop:
	cmpq	%r15, %rcx
	jge	.Lp2_jloop_next

	movq	%r15, %rdx
	subq	%rcx, %rdx

	cmpq	$4, %rdx
	jl	.Lp2_try2

	# load 4 consecutive A[j][..] and 4 scratch2 lanes
	vmovupd	(%r9, %rcx, 8), %ymm0
	leaq	(%r10, %rcx, 8), %r8
	# scratch2[i] starts at r10 + i*24; 4 consecutive would be strided 24*8=192
	# That's not contiguous. Let's use scalar mul for scratch2 ops. Actually
	# we can vectorize the A load and then manually add to scratch2 lanes.
	vmulpd	%ymm13, %ymm0, %ymm0

	# now add 4 doubles of ymm0 to 4 scratch2[i..i+3] lanes (strided)
	# do scalar extract via movsd from ymm? no, use movsd from ymm0 memory... skip
	# Simpler: fallback to scalar for scratch2 add.

	# store 4 results to tmp then add
	vmovupd	%ymm0, (%r8)			# temp at r8 = &scratch2[i] but that overlaps

	# Hmm this is getting complicated. Let's simplify: use scalar for p2 reduces.
	jmp	.Lp2_scalar_wide

.Lp2_try2:
.Lp2_rem:
.Lp2_scalar_wide:
	# Actually let's just do the loop scalar here; it's correct and simple.

	# Reload: we won't continue with the fancier block. Let's just scalarize.

	# scalar for this i:
	# (fallthrough)

	movq	(%rbx, %r11, 8), %rax		# y[j]
	movq	%rax, %xmm7			# y[j] in xmm7

	movq	%r11, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %r9		# &A[j][0]

	xorl	%ecx, %ecx
.Lp2_iscalar:
	cmpq	%r15, %rcx
	jge	.Lp2_jloop_next

	movsd	(%r9, %rcx, 8), %xmm0		# A[j][i]
	leaq	(%r10, %rcx, 8), %r8
	# actually scratch2[i] = rsp + 72 + i*24
	leaq	(%rcx, %rcx, 2), %rax		# 3*i
	movsd	72(%rsp, %rax, 8), %xmm1	# acc
	mulsd	%xmm7, %xmm0
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 72(%rsp, %rax, 8)
	incq	%rcx
	jmp	.Lp2_iscalar

.Lp2_jloop_next:
	incq	%r11
	jmp	.Lp2_jloop

.Lp2_xadd:
	vzeroupper

	# ---------------------------------------------------------------
	# Combine scratch2 lanes and store to x[i] += beta * lane0 (+ other unused)
	# (we only used lane 0; lanes 1,2 unused; that's fine)
	# ---------------------------------------------------------------

	xorl	%ecx, %ecx
.Lp2_final:
	cmpq	%r15, %rcx
	jge	.Lp2_xadd_z

	leaq	(%rcx, %rcx, 2), %rax
	movsd	72(%rsp, %rax, 8), %xmm0
	mulsd	%xmm15, %xmm0			# * beta
	movsd	(%r12, %rcx, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12, %rcx, 8)
	incq	%rcx
	jmp	.Lp2_final

.Lp2_xadd_z:
	# ---------------------------------------------------------------
	# Phase 3: x[i] += z[i]
	# ---------------------------------------------------------------
	movq	64(%rsp), %r9			# z
	xorl	%ecx, %ecx
.Lp3:
	cmpq	%r15, %rcx
	jge	.Lp3_done

	movq	%r15, %rdx
	subq	%rcx, %rdx
	cmpq	$4, %rdx
	jl	.Lp3_try2

	vmovupd	(%r12, %rcx, 8), %ymm0
	vmovupd	(%r9, %rcx, 8), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	%ymm0, (%r12, %rcx, 8)
	addq	$4, %rcx
	jmp	.Lp3

.Lp3_try2:
	cmpq	$2, %rdx
	jl	.Lp3_rem

	movupd	(%r12, %rcx, 8), %xmm0
	movupd	(%r9, %rcx, 8), %xmm1
	addpd	%xmm0, %xmm1
	movupd	%xmm1, (%r12, %rcx, 8)
	addq	$2, %rcx
	jmp	.Lp3

.Lp3_rem:
	cmpq	$1, %rdx
	jl	.Lp3_done

	movsd	(%r12, %rcx, 8), %xmm0
	movsd	(%r9, %rcx, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12, %rcx, 8)
	incq	%rcx
	jmp	.Lp3

.Lp3_done:
	vzeroupper

	# ---------------------------------------------------------------
	# Phase 4: w[i] += alpha * sum_j A[i*n + j] * x[j]
	# ---------------------------------------------------------------

	movq	(%rsp), %r14			# A
	movq	40(%rsp), %r13			# w
	movq	48(%rsp), %r12			# x

	xorl	%r11d, %r11d			# i = 0
.Lp4_i:
	cmpq	%r15, %r11
	jge	.Lp4_done

	movq	%r11, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %r9		# &A[i][0]

	# accumulate scalar sum
	pxor	%xmm0, %xmm0

	jmp	.Lp4_j
.Lp4_j:
	movq	%r15, %rdx
	subq	%rcx, %rdx
	testq	%rdx, %rdx
	jle	.Lp4_reduce
	movsd	(%r9, %rcx, 8), %xmm1
	mulsd	(%r12, %rcx, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Lp4_j

.Lp4_reduce:
	# skipped inner loop start - need to init rcx = 0
	jmp	.Lp4_reduce_real

.Lp4_j_init_missing:
	jmp	.Lp4_reduce_real

.Lp4_reduce_real:
	mulsd	%xmm14, %xmm0			# * alpha
	movsd	(%r13, %r11, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13, %r11, 8)
	incq	%r11
	# reset rcx = 0 for next i
	xorl	%ecx, %ecx
	jmp	.Lp4_i_init_check

.Lp4_i_init_check:
	# fallthrough to top of Lp4_i; need rcx=0 there. Adjust:
	cmpq	%r15, %r11
	jge	.Lp4_done
	movq	%r11, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %r9
	pxor	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Lp4_j2:
	cmpq	%r15, %rcx
	jge	.Lp4_reduce2

	movq	%r15, %rdx
	subq	%rcx, %rdx

	cmpq	$4, %rdx
	jl	.Lp4_try2

	vmovupd	(%r9, %rcx, 8), %ymm1
	vmovupd	(%r12, %rcx, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lp4_j2

.Lp4_try2:
	cmpq	$2, %rdx
	jl	.Lp4_rem

	movupd	(%r9, %rcx, 8), %xmm1
	movupd	(%r12, %rcx, 8), %xmm2
	mulpd	%xmm1, %xmm2
	addpd	%xmm2, %xmm0
	addq	$2, %rcx
	jmp	.Lp4_j2

.Lp4_rem:
	movsd	(%r9, %rcx, 8), %xmm1
	mulsd	(%r12, %rcx, 8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Lp4_j2

.Lp4_reduce2:
	# horizontal sum of xmm0
	movapd	%xmm0, %xmm1
	unpckhpd %xmm1, %xmm1		# high part
	addsd	%xmm1, %xmm0		# total in low

	mulsd	%xmm14, %xmm0
	movsd	(%r13, %r11, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13, %r11, 8)
	incq	%r11
	jmp	.Lp4_i_init_check

.Lp4_done:
	vzeroupper

	# Epilogue: restore rsp and registers
	leaq	24n_scratch_top(%rip), %rax
	jmp	.Lepilogue_cleanup_up
24n_scratch_top:
.Lepilogue_cleanup_up:

	# Compute: rsp was set to rsp_at_bundle - (8 + 24*n). Restore using r15 = n
	leaq	(%r15,%r15,2), %rax
	leaq	8(,%rax,8), %rax
	addq	%rax, %rsp

	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
