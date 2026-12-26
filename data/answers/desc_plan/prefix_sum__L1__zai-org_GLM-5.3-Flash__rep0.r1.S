# void prefix_sum(long n, const long *a, long *out)
# GNU as, AT&T syntax, x86-64 Linux SysV, AVX2.
#
# Strategy:
#  - n < 8: fully scalar loop.
#  - n >= 8: scalar bootstrap of out[0..3], then a vector loop processing
#    groups of 4 using four overlapping unaligned loads:
#      out[j] = a[j] + a[j-1] + a[j-2] + a[j-3] + s,   s = out[j-4]
#    carried between groups as a broadcast of the last output of the
#    previous group.  Finally a scalar tail of (n-4) mod 4 elements.

	.text
	.p2align 4
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# %rdi = n, %rsi = a, %rdx = out

	cmpq	$8, %rdi
	jl	.Lsmall_init

	# ---------------- bootstrap: out[0..3] scalar ----------------
	xorl	%r10d, %r10d		# s = 0
	xorl	%r8d, %r8d		# i = 0
.Lboot:
	addq	(%rsi), %r10		# s += a[i]
	movq	%r10, (%rdx)		# out[i] = s
	addq	$8, %rsi
	addq	$8, %rdx
	incq	%r8
	cmpq	$4, %r8
	jb	.Lboot
	# r10 = out[3] = sum of a[0..3], r8 = 4, rsi -> a[4], rdx -> out[4]

	# broadcast carry into all four qword lanes of ymm0
	# (AT&T: source is first -> GPR to XMM is "vmovq %r10, %xmm0")
	vmovq	%r10, %xmm0
	vpbroadcastq %xmm0, %ymm0

	# k = ((n - 4) & ~3) >> 2  (>= 1 since n >= 8)
	leaq	-4(%rdi), %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %rcx

	# ---------------- vector loop: groups of 4 ----------------
	# invariant: %rsi -> a[i], %rdx -> out[i], %r8 = i,
	#            ymm0 = broadcast of out[i-1]
	.p2align 4
.Lvec:
	vmovdqu	(%rsi), %ymm1		# a[i..i+3]
	vmovdqu	-8(%rsi), %ymm2		# a[i-1..i+2]
	vmovdqu	-16(%rsi), %ymm3	# a[i-2..i+1]
	vmovdqu	-24(%rsi), %ymm4	# a[i-3..i]
	vpaddq	%ymm2, %ymm1, %ymm1
	vpaddq	%ymm3, %ymm1, %ymm1
	vpaddq	%ymm4, %ymm1, %ymm1
	vpaddq	%ymm0, %ymm1, %ymm1	# + carry s
	vmovdqu	%ymm1, (%rdx)		# out[i..i+3]
	vpermq	$0xff, %ymm1, %ymm0	# broadcast out[i+3] for next group
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$4, %r8
	decq	%rcx
	jne	.Lvec

	# ---------------- scalar tail: indices bound..n-1 ----------------
	movq	-8(%rdx), %r10		# r10 = out[bound-1] (last stored qword)
	cmpq	%rdi, %r8
	jae	.Ldone
.Ltail:
	addq	(%rsi), %r10		# s += a[i]
	movq	%r10, (%rdx)		# out[i] = s
	addq	$8, %rsi
	addq	$8, %rdx
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Ltail
.Ldone:
	vzeroupper
	ret

	# ---------------- small n: fully scalar ----------------
.Lsmall_init:
	xorl	%r10d, %r10d		# s = 0
	xorl	%r8d, %r8d		# i = 0
.Lsmall:
	addq	(%rsi), %r10		# s += a[i]
	movq	%r10, (%rdx)		# out[i] = s
	addq	$8, %rsi
	addq	$8, %rdx
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lsmall
	vzeroupper
	ret

	.size prefix_sum, . - prefix_sum
