	.file	"trmv.S"
	.text
	.p2align	4
	.globl	trmv
	.type	trmv, @function
trmv:
	# ------------------------------------------------------------------
	# void trmv(long n, const double *L, const double *x, double *y)
	#
	# System V AMD64 entry state:
	#   rdi = n   rsi = L   rdx = x   rcx = y
	#
	# Register roles used throughout (only volatile registers are used,
	# no callee-saved register is touched, no stack frame is created):
	#   rdi  = n (constant)
	#   rdx  = base of x (constant)
	#   r8   = &y[i], +8 bytes per row
	#   r9   = m = i+1 (number of entries of row i to sum), 1 .. n
	#   r11  = 8*n, the byte stride between consecutive rows of L
	#   rsi  = base of the current row of L, += r11 per row
	#   r10  = walking pointer into the current row of L
	#   rcx  = walking pointer into x (re-anchored at rdx each row)
	#   rax  = vector-chunk counter, then scalar-tail counter
	#   ymm0 = 4-lane accumulator for the vector part of the row
	#   xmm3 = scalar accumulator (reduced vector sum + scalar tail)
	# ------------------------------------------------------------------

	movq	%rcx, %r8		# r8 = &y[0]
	leaq	(,%rdi,8), %r11		# r11 = row stride of L in bytes = 8*n
	movq	$1, %r9			# r9 = m = i+1, starts at row i = 0

.Lrow_test:
	# Process rows while m = i+1 <= n  (exactly n iterations for n >= 1)
	cmpq	%rdi, %r9
	jg	.Ldone

	# ------------------------- row i setup ---------------------------
	movq	%rsi, %r10		# walk the current row of L
	movq	%rdx, %rcx		# restart the walk of x at x[0]
	vxorpd	%ymm0, %ymm0, %ymm0	# clear the 4-lane accumulator

	# ------------------- vector part: 4*floor(m/4) -------------------
	movq	%r9, %rax
	shrq	$2, %rax		# rax = floor(m/4) chunks of 4
	je	.Lvec_done		# m = 1, 2 or 3: no vector work at all

.Lvec:
	vmovupd	(%r10), %ymm1		# L[i][4k .. 4k+3]
	vmovupd	(%rcx), %ymm2		# x[4k .. 4k+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r10		# next 4 entries of the row
	addq	$32, %rcx		# next 4 entries of x
	decq	%rax
	jnz	.Lvec

.Lvec_done:
	# ----- horizontal reduction of ymm0 -> low lane of xmm3 ----------
	vextractf128	$1, %ymm0, %xmm4	# [a2 a3]
	vaddpd	%xmm4, %xmm0, %xmm5		# [a0+a2  a1+a3]
	vpermilpd	$1, %xmm5, %xmm4	# [a1+a3  a0+a2]
	vaddsd	%xmm5, %xmm4, %xmm3		# (a0+a2)+(a1+a3)

	# --------------- scalar tail: m mod 4 = 0..3 ---------------------
	movq	%r9, %rax
	andq	$3, %rax		# remaining columns (i+1) & 3
	je	.Ltail_done

.Ltail:
	vmovsd	(%r10), %xmm4		# L[i][j]
	vmulsd	(%rcx), %xmm4, %xmm4	# * x[j]
	vaddsd	%xmm4, %xmm3, %xmm3
	addq	$8, %r10
	addq	$8, %rcx
	decq	%rax
	jnz	.Ltail

.Ltail_done:
	# ------------------------ finish the row -------------------------
	vmovsd	%xmm3, (%r8)		# y[i] = sum
	addq	$8, %r8			# &y[i+1]
	addq	%r11, %rsi		# next row of L
	incq	%r9			# m = i+2
	jmp	.Lrow_test

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
