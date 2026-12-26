	.text
	.globl	dot
	.type	dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n (>= 1), rsi = x, rdx = y
#   result returned in xmm0
#
# All loads are unaligned. No stack use, no callee-saved registers touched.

dot:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator 1 (lanes 0..3)
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 2 (lanes 4..7)

# ---- Stage A: main loop, 8 doubles per iteration ----
	cmpq	$8, %rdi
	jb	.Lcheck4
.Lloop8:
	vmovupd	(%rsi), %ymm2		# x[i..i+3]
	vmulpd	(%rdx), %ymm2, %ymm2	# x[i..i+3] * y[i..i+3]
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%rsi), %ymm3		# x[i+4..i+7]
	vmulpd	32(%rdx), %ymm3, %ymm3	# x[i+4..i+7] * y[i+4..i+7]
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$64, %rsi		# 8 doubles * 8 bytes
	addq	$64, %rdx
	subq	$8, %rdi
	cmpq	$8, %rdi
	jae	.Lloop8

# ---- Stage B: single 4-wide step (0..7 remain here) ----
.Lcheck4:
	cmpq	$4, %rdi
	jb	.Lreduce
	vmovupd	(%rsi), %ymm2
	vmulpd	(%rdx), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rsi		# 4 doubles * 8 bytes
	addq	$32, %rdx
	subq	$4, %rdi

# ---- Stage C: horizontal reduction ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0	# 4 partial sums in ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 partial sums in xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# scalar sum in low 64 bits

# ---- Stage D: scalar tail (0..3 remain) ----
	testq	%rdi, %rdi
	jz	.Ldone
.Ltail:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
