# prefix_sum(n, a, out) -- x86-64, System V, GNU as, AT&T
#
#   s = 0;
#   for (i = 0; i < n; i++) { s += a[i]; out[i] = s; }
#
# Implementation notes (deliberately conservative):
#   * Only 128-bit VEX.128 (AVX) forms are used: vmovdqu, vpxor, vpaddq,
#     vpslldq (in 128-bit form there is no per-lane quirk: it shifts the
#     whole register toward the higher qword, filling with zeros),
#     vpunpckhqdq, vmovq.  No 256-bit byte-shifts, blends or permutes.
#   * 4 elements are processed per iteration:
#       xmm0 = [x0,x1]  ->  [x0, x0+x1]
#       xmm1 = [x2,x3]  ->  [x2, x2+x3]  -> + (x0+x1) => [x0+x1+x2, x0+x1+x2+x3]
#     then the running total (broadcast in xmm3) is added to both halves,
#     both halves are stored, and xmm3 becomes the broadcast of the last
#     stored value (the new running total).
#   * The remaining n mod 4 elements are finished by a scalar loop.
#   * Only volatile registers are used; no stack, no calls.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	vpxor	%xmm3, %xmm3, %xmm3		# xmm3 = [s, s], s = 0

	cmpq	$4, %rdi
	jl	.Ltail

	.p2align 4
.Lvec:
	# ---- load 4 elements (2 unaligned 128-bit loads) ----
	vmovdqu	(%rsi), %xmm0			# xmm0 = [x0, x1]
	vmovdqu	16(%rsi), %xmm1			# xmm1 = [x2, x3]

	# ---- local inclusive scan of the lower half: [x0, x0+x1] ----
	vpslldq	$8, %xmm0, %xmm2		# xmm2 = [0, x0]
	vpaddq	%xmm2, %xmm0, %xmm0		# xmm0 = [x0, x0+x1]

	# ---- local inclusive scan of the upper half: [x2, x2+x3] ----
	vpslldq	$8, %xmm1, %xmm2		# xmm2 = [0, x2]
	vpaddq	%xmm2, %xmm1, %xmm1		# xmm1 = [x2, x2+x3]

	# ---- carry the half-block sum c = x0+x1 into the upper half ----
	vpunpckhqdq %xmm0, %xmm0, %xmm2		# xmm2 = [c, c]
	vpaddq	%xmm2, %xmm1, %xmm1		# xmm1 = [c+x2, c+x2+x3]

	# ---- add the running total (broadcast in xmm3) and store ----
	vpaddq	%xmm3, %xmm0, %xmm0		# [s+x0, s+x0+x1]
	vpaddq	%xmm3, %xmm1, %xmm1		# [s+x0+x1+x2, s+x0+x1+x2+x3]
	vmovdqu	%xmm0, (%rdx)			# out[i], out[i+1]
	vmovdqu	%xmm1, 16(%rdx)			# out[i+2], out[i+3]

	# ---- new running total = last stored value, replicated ----
	vpunpckhqdq %xmm1, %xmm1, %xmm3		# xmm3 = [s', s']

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lvec

.Ltail:
	# ---- scalar finish: the last n mod 4 elements ----
	vmovq	%xmm3, %rax			# rax = s
	testq	%rdi, %rdi
	jle	.Ldone

	.p2align 4
.Lsloop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
