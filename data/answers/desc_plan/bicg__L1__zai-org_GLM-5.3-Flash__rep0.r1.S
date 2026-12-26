# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# A: n x m row-major (element (i,j) at A[i*m + j]); s,p: m doubles; q,r: n doubles.
# System V AMD64, GNU as, AT&T syntax, AVX2 (no FMA, no AVX-512), no calls.
#
# Per row i:
#   q[i] = sum_j A[i][j] * p[j]
#   s[j] += r[i] * A[i][j]   (combined into the same inner loop pass)

	.text
	.globl bicg
	.type bicg, @function
bicg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# 7th argument (r) was at [rsp+8] on entry; after 6 pushes it is [rsp+56]
	movq	56(%rsp), %r13		# r13 -> r[0]

	movq	%rdi, %r14		# r14 = m
	movq	%r14, %r15
	shlq	$3, %r15		# r15 = m*8 (A row stride in bytes)
	movq	%rdx, %rbx		# rbx -> A row start
	movq	%rcx, %rbp		# rbp -> s
	movq	%r9, %r12		# r12 -> p (r8 already -> q, kept)

	# ---- Step 1: zero s[0..m-1] ----
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbp, %r10		# r10 -> s
	movq	%r14, %r11		# r11 = m
.Lzero_vec:
	cmpq	$4, %r11
	jl	.Lzero_tail
	vmovupd	%ymm0, (%r10)
	addq	$32, %r10
	subq	$4, %r11
	jmp	.Lzero_vec
.Lzero_tail:
	testq	%r11, %r11
	jle	.Lzero_done
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%r11
	jmp	.Lzero_tail
.Lzero_done:

	# ---- Step 2: outer row loop, n iterations ----
	movq	%rsi, %rcx		# rcx = n
.Lrow_loop:
	vbroadcastsd	(%r13), %ymm3	# ymm3 = r[i] broadcast
	vxorpd	%ymm0, %ymm0, %ymm0	# q accumulator

	movq	%rbx, %rax		# rax -> A[i][j]
	movq	%r12, %rdx		# rdx -> p[j]
	movq	%rbp, %r10		# r10 -> s[j]
	movq	%r14, %r11
	shrq	$2, %r11		# vector block count = m >> 2
.Lcol_vec:
	testq	%r11, %r11
	jle	.Lcol_tail_setup
	vmovupd	(%rax), %ymm1		# ymm1 = A[i][j..j+3]   (kept raw)
	vmovupd	(%rdx), %ymm2		# ymm2 = p[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm5	# ymm5 = A * p         (do not clobber ymm1)
	vaddpd	%ymm5, %ymm0, %ymm0	# q acc += A*p
	vmovupd	(%r10), %ymm4		# ymm4 = s[j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm4	# ymm4 = s * r[i]
	vaddpd	%ymm1, %ymm4, %ymm4	# ymm4 += A (raw block)
	vmovupd	%ymm4, (%r10)		# store s[j..j+3]
	addq	$32, %rax
	addq	$32, %rdx
	addq	$32, %r10
	decq	%r11
	jmp	.Lcol_vec
.Lcol_tail_setup:
	movq	%r14, %r11
	andq	$3, %r11		# tail count = m & 3
.Lcol_tail:
	testq	%r11, %r11
	jle	.Lcol_done
	vmovsd	(%rax), %xmm1		# A[i][j]  (kept raw)
	vmovsd	(%rdx), %xmm2		# p[j]
	vmulsd	%xmm2, %xmm1, %xmm5	# xmm5 = A*p
	vaddsd	%xmm5, %xmm0, %xmm0	# q acc += A*p
	vmovsd	(%r10), %xmm4		# s[j]
	vmulsd	%xmm3, %xmm4, %xmm4	# s * r[i]
	vaddsd	%xmm1, %xmm4, %xmm4	# + A element (raw)
	vmovsd	%xmm4, (%r10)		# store s[j]
	addq	$8, %rax
	addq	$8, %rdx
	addq	$8, %r10
	decq	%r11
	jmp	.Lcol_tail
.Lcol_done:
	# horizontal reduction of ymm0 -> q[i]
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# {a0+a2, a1+a3}
	vhaddpd	%xmm0, %xmm0, %xmm0	# {sum, sum}
	vmovsd	%xmm0, (%r8)		# q[i] = sum

	addq	$8, %r8			# next q element
	addq	$8, %r13		# next r element
	addq	%r15, %rbx		# next row of A (stride 8*m)
	decq	%rcx
	jne	.Lrow_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size bicg, .-bicg
