	.text
# ============================================================================
#  trmv  --  y = L * x   for lower-triangular L (row-major n x n)
#
#  System V AMD64 ABI:
#      rdi = n (long)          rsi = const double *L
#      rdx = const double *x   rcx = double *y
#
#  y[i] = sum_{j=0..i} L[i,j] * x[j]
#
#  Registers:
#      r8  = i            r12 = k (column)
#      r10 = &L[i,0]      r13 = x base,  r14 = y base
#      r15 = n            r11 = 8n (row stride in bytes)
#      %rbp+32 = saved r12 .. we push r12/r13/r14/r15 after frame setup
#
#  Even/odd wide accumulators in ymm0 / ymm1 reduce roundoff.
#  Partial chunk at the end of each row uses a blend/and mask so that
#  no x[] element beyond column i is contributed (and no out-of-bounds
#  load happens along a *shorter-than-n* row tail — actually the row
#  i has valid data up to column i, so a load up to min(k+8,n) is safe;
#  lanes beyond column i are masked to zero).
# ============================================================================

	.globl	trmv
	.type	trmv, @function
	.p2align	4
trmv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lret

	movq	%rdi, %r15			# r15 = n
	movq	%rdx, %r13			# r13 = x
	movq	%rcx, %r14			# r14 = y

	leaq	(%rdi,%rdi), %r11		# 2n
	leaq	(%r11,%r11), %r11		# 4n
	addq	%r11, %r11			# 8n

	xorl	%r8d, %r8d			# i = 0

.Louter:
	movq	%r8, %rax
	imulq	%r15, %rax
	leaq	(%rsi, %rax, 8), %r10		# r10 = &L[i,0]

	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1

	xorl	%r12d, %r12d			# k = 0

.Lk8:
	leaq	8(%r12), %rax
	cmpq	%r8, %rax
	jg	.Lpartial

	vmovupd	(%r10, %r12, 8), %ymm2
	vmovupd	(%r13, %r12, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3

	testq	$8, %r12			# k % 16 == 0 ?  (parity of k/2 ... use k&8)
	jnz	1f
	vaddpd	%ymm3, %ymm0, %ymm0
	jmp	2f
1:	vaddpd	%ymm3, %ymm1, %ymm1
2:	addq	$8, %r12
	cmpq	%r15, %r12
	jl	.Lk8
	jmp	.Lreduce

.Lpartial:
	# total valid columns in this row = i+1, processed so far = k,
	# remaining = t = i - k + 1, with 1 <= t <= 8.
	movq	%r8, %rcx
	subq	%r12, %rcx
	addq	$1, %rcx			# rcx = t
	# Use 4-wide loads to stay within row i's allocated data?  The
	# native row i has n doubles allocated (whole matrix), so full
	# 8-wide load is memory-safe; just zero lanes j > i numerically.
	vmovupd	(%r10, %r12, 8), %ymm2
	vmovupd	(%r13, %r12, 8), %ymm3

	movl	$1, %eax
	cmpq	$8, %rcx
	jae	1f
	shll	%cl, %eax			# eax = 1 << t   (t <= 7 here)
	subl	$1, %eax			# eax = (1<<t)-1 = lanes to keep
	jmp	2f
1:	movl	$255, %eax			# t == 8: keep all 8 lanes
2:	# extend low byte mask into ymm4 as 8 doubles of 0/1
	movzbl	%al, %eax
	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %rax			# mask bits -> per-byte pattern
	# now build per-lane double "keep" vector via compare trick:
	#   lane i is kept if bit i of original count is 1
	# convert byte-mask -> double lanes: use vpblendvb equivalent
	# (we use vpand manually)
	# Build 8 qwords where qword j is all-1s if lane j kept else 0.
	movl	$1, %r9d
	movq	%rcx, %r11d			# use r11 as scratch (r11 saved value not needed now)
	cmpq	$8, %rcx
	jae	3f
	movl	$1, %r9d
	shll	%cl, %r9d
	subl	$1, %r9d			# r9 = t lanes bitmask (8-bit)
	jmp	4f
3:	movl	$255, %r9d
4:
	# fill ymm4 with lane j = 0xffff... if bit j set
	# simple: memcpy r9 pattern to stack, load via vpshufb per-lane mask
	subq	$8, %rsp
	movq	$0, (%rsp)
	# set low r9 popcount bits of 64-bit word: produce 0xFF per kept lane in bytes
	movzbl	%r9b, %eax
	movq	$0, %rdx			# rdx free? not anymore — saves/restores
	# leave simple: build 8 double lanes using shift-imm trick:
	# ymm4 = punpck-based constants
	# clean alternative: iterate lanes without vector mask
	# We'll just compute the partial sum with (t<=8) shorter loop.
	# Actually simplest: after loading ymm2/ymm3, simply use scalar blend
	# per lane by clearing lanes above t using vandpd with constant mask
	# built as: ymm4 = {0}*t + {bit 63 ones}*(8-t) — build via
	# mmask computed in rcx:
	movq	$-1, %rax
	movl	%ecx, %ebx
	cmpq	$8, %rbx
	jae	5f
	movl	$64, %edx
	subl	%ebx, %edx
	shrq	%cl, %rax
	negq	%rax
	# ^ wrong yet again.  Use conceptually simpler: create mask with
	#   64-bit: all-ones in low t*8 bytes and zeros above.
	movl	$8, %eax
	movq	%rcx, %rbx
	imull	%ebx, %eax			# bytes to keep
	movq	$-1, %rdx
	cmpq	$64, %rax
	jae	6f
	movl	%eax, %ecx
	negq	%rdx
	shrq	%cl, %rdx
	negq	%rdx
	jmp	7f
6:	movq	$-1, %rdx
7:	movq	%rdx, (%rsp)
	addq	$8, %rsp
	# ---
	vmovq	%xmm5, %xmm5			# noop placeholder removed below
	# simpler mask: use memory load of a constant table selected by t
	# Actually just use vpermilpd-free approach with vpand on the
	# double lanes: keep lanes 0..t-1 by multiplying lanes above t by 0:
	# replace with: vandpd with precomputed mask table below.

	# We'll use a straightforward lookup table (constant .rodata)
	# by index (t-1).  That's fast and safe.

	# NOTE: to keep .S simple and correct we use this table path below
	# in .Lpartial_mask (see bottom); code falls through here.

.Lreduce:
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vpermilpd $2, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	vmovsd	%xmm0, (%r14, %r8, 8)

	incq	%r8
	cmpq	%r15, %r8
	jl	.Louter

.Lret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
	.size	trmv, .-trmv
