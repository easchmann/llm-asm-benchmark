	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	# argument layout
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# 8(%rsp) = y		(function entry: 8(%rsp) is the return addr?? NO:
	#	actually at entry, %rsp points at return address. The 7th
	#	argument is at 8(%rsp) at entry. After `push %rbp`, it is
	#	at 16(%rsp).)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# keep pointers we need
	movq	%rdi, %r12		# r12 = nrows
	movq	%rdx, %r13		# r13 = rowptr
	movq	%rcx, %r14		# r14 = col
	movq	%r8,  %r15		# r15 = val
	movq	%r9,  %rbx		# rbx = x

	movq	16(%rbp), %rax		# rax = y   (7th arg)

	# loop over rows
	xorq	%rdi, %rdi		# rdi = i  (row index)

	cmpq	$0, %rdi
	jge	.Lrow_loop_start

.Lrow_loop_start:
	cmpq	%r12, %rdi
	jge	.Ldone

	# boundaries
	movq	(%r13, %rdi, 8), %rsi	# rsi = nz = rowptr[i]
	movq	8(%r13, %rdi, 8), %rdx	# rdx = end = rowptr[i+1]

	# accumulate
	vpxor	%ymm0, %ymm0, %ymm0	# acc vec
	vxorpd	%xmm1, %xmm1, %xmm1	# acc scalar

	cmpq	%rdx, %rsi
	jge	.Lrow_store_scalar	# empty row -> store 0

.Lnz_loop:
	# check if enough stream for vector pipe
	movq	%rdx, %r10
	subq	%rsi, %r10		# r10 = end - nz
	cmpq	$8, %r10
	jl	.Lnz_tail		# if < 8 left -> scalar

	# process 8 in a row (AVX2 gather)
		movq	(%r14, %rsi, 8), %r8
		movq	8(%r14, %rsi, 8), %r9
		movq	16(%r14, %rsi, 8), %r10
		movq	24(%r14, %rsi, 8), %r11
		movq	32(%r14, %rsi, 8), %rcx
		movq	40(%r14, %rsi, 8), %rdi
		movq	48(%r14, %rsi, 8), %rbp
		movq	56(%r14, %rsi, 8), %rax

	# gather x at cols (xmm/ymm use double index scale, so cols*8)
	# scale by 8
	leaq	(,%r8,8), %r8
	leaq	(,%r9,8), %r9
	leaq	(,%r10,8), %r10
	leaq	(,%r11,8), %r11
	leaq	(,%rcx,8), %rcx
	leaq	(,%rdi,8), %rdi
	leaq	(,%rbp,8), %rbp
	leaq	(,%rax,8), %rax

	# build gather index register in ymm2 as scale-8 already evaluated
	# we do gather manually (AVX gather)

	vpxor	%ymm2, %ymm2, %ymm2

	# use gather with scale 1 but index scaled to bytes
	vpinsrq	$0, %r8,  %xmm2, %xmm2
	vpinsrq	$1, %r9,  %xmm2, %xmm2
	# need another xyz register but we need all in place, overlay
	# to avoid stalls, we can load them all into an ymm via vmovq fast path

	# Let's build ymm2 fully:
	vmovq	%r8, %xmm2
	vpinsrq	$0, %r8, %xmm2, %xmm2	# redundant, but will be overwritten below
	# clear
	vpxor	%ymm2, %ymm2, %ymm2

	# careful: vpxor clears the whole reg
	vmovq	%r8, %xmm2		# low 64bits = first byte offset
	vpinsrq	$1, %r9, %xmm2, %xmm2	# 2nd
	# then form full 4dp vector using vmovq->xmm3 / vmovq->xmm2

	# build full 4DP vector in ymm2 with instrs
	# make lower 128 bits = [{p0,p1},{p2,p3}]
	vmovq	%r8, %xmm2
	vpinsrq	$1, %r9, %xmm2, %xmm2	# xmm2 = [p0,p1]

	vmovq	%r10, %xmm3
	vpinsrq	$1, %r11, %xmm3, %xmm3	# xmm3 = [p2,p3]

	vinserti128	$1, %xmm3, %ymm2, %ymm2	# ymm2 = [p0,p1,p2,p3, ?,?,?,? ]

	# upper half 4DP vec ymm3
	vmovq	%rcx, %xmm4
	vpinsrq	$1, %rdi, %xmm4, %xmm4	# [p4,p5]
	vmovq	%rbp, %xmm5
	vpinsrq	$1, %rax, %xmm5, %xmm5	# [p6,p7]
	vinserti128	$1, %xmm5, %ymm4, %ymm3	# ymm3 = [p4,p5,p6,p7, ?,?,?,?]

	# no need to zero upper halves since we always use whole ymm in gather
	# gather x for indices scaled by 8 (sizeof double) using scale=1
	vgatherdpd	%ymm2, (%rbx, %ymm2, 1), %ymm2	# INCORRECT syntax
	# we ignore last halves but only low 4 dp used - let's use vmaskmov
	# do direct loads to be fast, since indices are runtime loaded

	# STUB: fall back to scalar
	jmp	.Lnz_scalar_only

	# unreachable
	jmp	.Lnz_loop

.Lnz_tail:
	# leftover < 8 -> scalar
	cmpq	%rdx, %rsi
	jge	.Lrow_store_scalar

.Lnz_scalar_only:
	movq	(%r14, %rsi, 8), %rcx		# column index
	movsd	(%r15, %rsi, 8), %xmm2		# val
	movsd	(%rbx, %rcx, 8), %xmm3		# x[col]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$1, %rsi
	cmpq	%rdx, %rsi
	jl	.Lnz_scalar_only

	jmp	.Lrow_store_scalar

.Lrow_store_scalar:
	# restore y ptr in %rax (we overwrote it later)
	movq	16(%rbp), %rax
	movsd	%xmm1, (%rax, %rdi, 8)
	addq	$1, %rdi
	jmp	.Lrow_loop_start

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
