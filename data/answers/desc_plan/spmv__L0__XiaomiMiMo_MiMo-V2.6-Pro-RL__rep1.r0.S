	.file	"spmv.s"
	.text
	.globl	spmv
	.type	spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64:
#   rdi = nrows          rdx = rowptr     r8  = val     16(%rsp) = y  (after push)
#   rsi = ncols (unused) rcx = col        r9  = x
#
# Register map used below:
#   rdi   rows left                rdx  walking rowptr pointer
#   r8    walking y pointer        r9   x base (constant)
#   r10   walking col pointer      rax  walking val pointer
#   r11   val base (constant)      rcx  col base (constant)
#   rsi   nonzeros left in row     rbx  scratch for col[k]  (callee saved)
#
#   xmm2..xmm5 = four partial sums (breaks the add dependency chain)
#   xmm1       = scratch
#
# VEX-encoded scalar SSE2/AVX2 forms only; no AVX-512, no FMA, no calls.
# The 7th argument is loaded through the stack, so y must not be freed by us.

spmv:
	pushq	%rbx				# scratch register (callee saved)

	movq	%r8, %r11			# r11 = val base
	movq	16(%rsp), %r8			# r8  = y base

.Lrow:
	movq	(%rdx), %rax			# rax = k_beg = rowptr[i]
	movq	8(%rdx), %rsi			# rsi = k_end = rowptr[i+1]
	subq	%rax, %rsi			# rsi = n = k_end - k_beg
	leaq	(%rcx,%rax,8), %r10		# r10 = col + k_beg
	leaq	(%r11,%rax,8), %rax		# rax = val + k_beg

	vxorpd	%xmm2, %xmm2, %xmm2		# empty rows yield exactly +0.0
	vxorpd	%xmm3, %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5

	testq	%rsi, %rsi
	jle	.Lstore				# empty / degenerate row
	cmpq	$4, %rsi
	jb	.Ltail				# 1..3 remaining -> scalar tail

	.p2align 4
.Lloop4:					# four independent chains per round
	movq	(%r10), %rbx
	vmovsd	(%r9,%rbx,8), %xmm1		# x[col[k]]
	vmulsd	(%rax), %xmm1, %xmm1		# x[col[k]] * val[k]
	vaddsd	%xmm1, %xmm2, %xmm2

	movq	8(%r10), %rbx
	vmovsd	(%r9,%rbx,8), %xmm1
	vmulsd	8(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	movq	16(%r10), %rbx
	vmovsd	(%r9,%rbx,8), %xmm1
	vmulsd	16(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4

	movq	24(%r10), %rbx
	vmovsd	(%r9,%rbx,8), %xmm1
	vmulsd	24(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5

	addq	$32, %r10
	addq	$32, %rax
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lloop4

.Ltail:						# 0..3 remaining (in order)
	testq	%rsi, %rsi
	jz	.Lstore
.Ltailloop:
	movq	(%r10), %rbx
	vmovsd	(%r9,%rbx,8), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	addq	$8, %r10
	addq	$8, %rax
	decq	%rsi
	jnz	.Ltailloop

.Lstore:					# horizontal reduction -> y[i]
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8)

	addq	$8, %r8				# y += 1
	addq	$8, %rdx			# rowptr += 1 (next row's pair)
	subq	$1, %rdi			# one row consumed
	jg	.Lrow				# also safe if nrows == 0

	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
