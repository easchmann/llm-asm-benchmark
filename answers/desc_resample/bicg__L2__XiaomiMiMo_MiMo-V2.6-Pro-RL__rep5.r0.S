	.file	"bicg.S"

	.text
	.globl	bicg
	.type	bicg, @function

/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   s = A^T * r     (s has m elements)
 *   q = A   * p     (q has n elements)
 *
 * A is row-major:  A(i,j) = A[i*m + j],  A is n x m.
 *
 * System V AMD64:
 *   rdi = m   rsi = n   rdx = A   rcx = s
 *   r8  = q   r9  = p   8(%rsp) = r
 *
 * Register use (all caller-saved except rbx, which is saved):
 *   rdi = m (constant)      rsi = row counter (n)
 *   rdx = A row cursor      rcx = s cursor (reset every row)
 *   r8  = q cursor          r9  = p base
 *   r10 = r cursor          r11 = p cursor / scratch
 *   rax = element counter   rbx = s base
 *   ymm15          = broadcast of r[i]
 *   ymm0..ymm7     = q partial sums (8 accumulators)
 *   ymm8,ymm9,ymm10= scratch (A chunk, p chunk, s chunk)
 *   xmm14          = scalar tail accumulator for q[i]
 */
bicg:
	movq	8(%rsp), %r10		# r pointer (load before pushing!)
	pushq	%rbx
	movq	%rcx, %rbx		# rbx = s base (never moves)

	# ---------------- zero s[0 .. m-1) ----------------
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %rax		# count = m
	movq	%rbx, %r11		# cursor = s
.Lzero:
	cmpq	$16, %rax
	jb	.Lzero_tail
	vmovupd	%ymm0,   0(%r11)
	vmovupd	%ymm0,  32(%r11)
	vmovupd	%ymm0,  64(%r11)
	vmovupd	%ymm0,  96(%r11)
	addq	$128, %r11
	subq	$16, %rax
	jmp	.Lzero
.Lzero_tail:
	testq	%rax, %rax
	jz	.Lzero_done
.Lzero_tail_lp:
	movq	$0, (%r11)
	addq	$8, %r11
	decq	%rax
	jnz	.Lzero_tail_lp
.Lzero_done:

	# ---------------- row loop ----------------
	.p2align 4
.Lrow:
	vbroadcastsd	(%r10), %ymm15		# ymm15 = [r[i],r[i],r[i],r[i]]

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm14, %ymm14, %ymm14

	movq	%rbx, %rcx		# s cursor = s base
	movq	%r9, %r11		# p cursor = p base
	movq	%rdi, %rax		# elements left in this row

	# ---- 64 element blocks: 8 chunks x 4 doubles, 8 accumulators ----
	cmpq	$64, %rax
	jb	.Lrest
	.p2align 4
.Lbig:
	vmovupd	  0(%rdx), %ymm8
	vmovupd	  0(%r11), %ymm9
	vmovupd	  0(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm0		# q partial 0 += a*p
	vfmadd231pd %ymm8, %ymm15, %ymm10	# s0 += a*r[i]
	vmovupd	  %ymm10, 0(%rcx)

	vmovupd	 32(%rdx), %ymm8
	vmovupd	 32(%r11), %ymm9
	vmovupd	 32(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm1
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	  %ymm10, 32(%rcx)

	vmovupd	 64(%rdx), %ymm8
	vmovupd	 64(%r11), %ymm9
	vmovupd	 64(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm2
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	  %ymm10, 64(%rcx)

	vmovupd	 96(%rdx), %ymm8
	vmovupd	 96(%r11), %ymm9
	vmovupd	 96(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm3
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	  %ymm10, 96(%rcx)

	vmovupd	128(%rdx), %ymm8
	vmovupd	128(%r11), %ymm9
	vmovupd	128(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm4
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	  %ymm10, 128(%rcx)

	vmovupd	160(%rdx), %ymm8
	vmovupd	160(%r11), %ymm9
	vmovupd	160(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm5
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	  %ymm10, 160(%rcx)

	vmovupd	192(%rdx), %ymm8
	vmovupd	192(%r11), %ymm9
	vmovupd	192(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm6
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	  %ymm10, 192(%rcx)

	vmovupd	224(%rdx), %ymm8
	vmovupd	224(%r11), %ymm9
	vmovupd	224(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm7
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	  %ymm10, 224(%rcx)

	addq	$256, %rdx
	addq	$256, %r11
	addq	$256, %rcx
	subq	$64, %rax
	cmpq	$64, %rax
	jae	.Lbig

	# ---- 4 element chunks ----
.Lrest:
	cmpq	$4, %rax
	jb	.Ltail
.Lvec:
	vmovupd	(%rdx), %ymm8
	vmovupd	(%r11), %ymm9
	vmovupd	(%rcx), %ymm10
	vfmadd231pd %ymm8, %ymm9, %ymm0
	vfmadd231pd %ymm8, %ymm15, %ymm10
	vmovupd	%ymm10, (%rcx)
	addq	$32, %rdx
	addq	$32, %r11
	addq	$32, %rcx
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lvec

	# ---- scalar tail (1..3 elements) ----
.Ltail:
	testq	%rax, %rax
	jz	.Lreduce
.Ltail_lp:
	vmovsd	(%rdx), %xmm8		# a
	vmovsd	(%r11), %xmm9		# p[j]
	vmovsd	(%rcx), %xmm10		# s[j]
	vfmadd231sd %xmm8, %xmm15, %xmm10	# s[j] += a*r[i]
	vfmadd231sd %xmm8, %xmm9, %xmm14	# qs += a*p[j]
	vmovsd	%xmm10, (%rcx)
	addq	$8, %rdx
	addq	$8, %r11
	addq	$8, %rcx
	decq	%rax
	jnz	.Ltail_lp

	# ---- horizontal reduction: q[i] ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0	# 4 lane partial sums
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm0, %xmm1, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	# xmm0[0] = vector sum
	vaddsd	%xmm14, %xmm0, %xmm0	# add scalar-tail partials
	vmovsd	%xmm0, (%r8)

	addq	$8, %r8			# next q[i]
	addq	$8, %r10		# next r[i]
	decq	%rsi
	jnz	.Lrow

	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
