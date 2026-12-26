	.text
	.globl spark_flattening
	.type spark_flattening, @function
	.align 16

	# Constants
	.align 8
.Lc_0_85:	.quad	0x3FA0000000000000
	.align 8
.Lc_0_75:	.quad	0x3FE5555555555555
	.align 8
.Lc_1e_99:	.quad	0x000F9E52C337B9F2
	.align 8
.Lc_1_0:	.quad	0x3FF0000000000000
	.align 8
.Lc_0_0:	.quad	0x0000000000000000
	.align 8
.Lc_0_10:	.quad	0x3FB999999999999A
	.align 8
.Lc_0_50:	.quad	0x3FE0000000000000
	.align 8
.Lc_neg1:	.quad	0xBFF0000000000000

spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = flat

	movq	$0, %rax		# rax = i

.Louter:
	cmpq	%r12, %rax
	je	.Ldone

	movsd	.Lc_1_0(%rip), %xmm7		# m = 1.0

	movq	%rax, %rcx
	subq	$1, %rcx		# rcx = ii = i - 1

.Linner:
	# r8 = 7 * ii
	movq	%rcx, %r8
	imulq	$7, %r8

	# r9 = &q[7*ii]
	lea	(%r13, %r8), %r9

	# dp = q[7*ii+32] - q[7*ii+18]
	movsd	32(%r9), %xmm0
	movsd	18(%r9), %xmm1
	subsd	%xmm1, %xmm0			# xmm0 = dp

	# dp2 = q[7*ii+39] - q[7*ii+11]
	movsd	39(%r9), %xmm2
	movsd	11(%r9), %xmm3
	subsd	%xmm3, %xmm2			# xmm2 = dp2

	# ad = |dp|
	movsd	%xmm0, %xmm4
	ucomisd	%xmm0, %xmm0
	jna	.Lad_dp			# dp >= 0 (or unordered)
	movsd	.Lc_neg1(%rip), %xmm5
	mulsd	%xmm0, %xmm5			# xmm5 = -dp
	movsd	%xmm5, %xmm4
	jmp	.Lafter_ad_dp
.Lad_dp:
	# ad = dp
.Lafter_ad_dp:

	# ad2 = |dp2|
	movsd	%xmm2, %xmm5
	ucomisd	%xmm2, %xmm2
	jna	.Lad_dp2
	movsd	.Lc_neg1(%rip), %xmm6
	mulsd	%xmm2, %xmm6			# xmm6 = -dp2
	movsd	%xmm6, %xmm5
	jmp	.Lafter_ad_dp2
.Lad_dp2:
	# ad2 = dp2
.Lafter_ad_dp2:

	# denom = max(ad2, 1e-99)
	movsd	.Lc_1e_99(%rip), %xmm6
	ucomisd	%xmm6, %xmm5
	cmovle	%xmm6, %xmm5			# if ad2 <= 1e-99, denom = 1e-99

	# beta = ad / denom
	movsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6			# xmm6 = beta

	# z = ad / (q[7*ii+26] * q[7*ii+25])
	movsd	25(%r9), %xmm1
	movsd	26(%r9), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm3, %xmm4			# xmm4 = z

	# f = (0.85 - beta) / 0.10
	movsd	.Lc_0_85(%rip), %xmm1
	subsd	%xmm6, %xmm1
	movsd	.Lc_0_10(%rip), %xmm3
	divsd	%xmm3, %xmm1			# xmm1 = f

	# Clamp f to [0, 1]
	movsd	.Lc_1_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm1
	cmovle	%xmm3, %xmm1			# if f <= 1.0, keep f; else f = 1.0
	# Wait, cmovle: if f <= 1.0, f = 1.0? No.
	# We want: if f > 1.0, f = 1.0. So if f > 1.0 (i.e., 1.0 < f), set f = 1.0.
	# ucomisd src, dst: compares dst with src. Sets flags as if dst - src.
	# ucomisd %xmm3 (1.0), %xmm1 (f): compares f with 1.0.
	# If f > 1.0, CF=0, so cmovae (CF=0) would move. But we want to cap at 1.0.
	# Let's redo: 
	# ucomisd %xmm1, %xmm3: compares 1.0 with f. If 1.0 < f, CF=0? 
	# Actually, ucomisd A, B: compares B with A. CF=1 if B < A.
	# To clamp f to <= 1.0: if f > 1.0, set f = 1.0.
	# ucomisd $1.0, f: sets CF=0 if f >= 1.0 (for ordered). 
	# Let's use a simpler approach with jumps or correct cmov.
	
	# Correct approach:
	# f = min(f, 1.0)
	# ucomisd %xmm1, %xmm3 where xmm3=1.0: compares 1.0 with f.
	# If 1.0 < f (i.e., f > 1.0), then CF=0, ZF=0. cmovb (CF=1) is false. cmovae (CF=0) is true.
	# We want to replace f with 1.0 if f > 1.0.
	# So: ucomisd %xmm1(f), %xmm3(1.0) -> compares f with 1.0.
	# If f > 1.0, CF=0. cmovae would move. 
	# movsd %xmm3, %xmm3 (no-op)
	# Let's just use:
	movsd	.Lc_1_0(%rip), %xmm3
	ucomisd	%xmm1, %xmm3		# compare f with 1.0. CF=0 if f > 1.0 (unordered also CF=0? No, unordered CF=1,ZF=1)
	# Actually for ordered: if f > 1.0, CF=0. if f <= 1.0, CF=1.
	# We want to set f=1.0 if f > 1.0. So if CF=0, move. That's cmovae.
	cmovae	%xmm3, %xmm1

	# f = max(f, 0.0)
	movsd	.Lc_0_0(%rip), %xmm3
	ucomisd	%xmm1, %xmm3		# compare f with 0.0. CF=0 if f > 0.0.
	# We want to set f=0.0 if f < 0.0. So if f < 0.0, CF=1. cmovb (CF=1) would move.
	cmovb	%xmm3, %xmm1

	# VELX check
	movsd	15(%r9), %xmm2		# Q(ii-1,VELX)
	movsd	29(%r9), %xmm3		# Q(ii+1,VELX)

	ucomisd	%xmm2, %xmm3		# compare Q(ii-1,VELX) with Q(ii+1,VELX).
	# If Q(ii-1,VELX) < Q(ii+1,VELX), CF=1.
	jb	.Lcond_true
	movsd	.Lc_1_0(%rip), %xmm1
	jmp	.Lafter

.Lcond_true:
	# fz = (0.75 - z) / 0.50
	movsd	.Lc_0_75(%rip), %xmm2
	subsd	%xmm4, %xmm2
	movsd	.Lc_0_50(%rip), %xmm3
	divsd	%xmm3, %xmm2			# xmm2 = fz

	# Clamp fz to [0, 1]
	movsd	.Lc_1_0(%rip), %xmm3
	ucomisd	%xmm2, %xmm3		# compare fz with 1.0
	cmovae	%xmm3, %xmm2		# if fz > 1.0, fz = 1.0

	movsd	.Lc_0_0(%rip), %xmm3
	ucomisd	%xmm2, %xmm3		# compare fz with 0.0
	cmovb	%xmm3, %xmm2		# if fz < 0.0, fz = 0.0

	# f = min(f, fz)
	# ucomisd %xmm2(fz), %xmm1(f): compares f with fz.
	# If f > fz, CF=0. cmovae would move fz to f.
	ucomisd	%xmm2, %xmm1
	cmovae	%xmm2, %xmm1			# if f > fz, f = fz

.Lafter:
	# m = min(m, f)
	# ucomisd %xmm1(f), %xmm7(m): compares m with f.
	# If m > f, CF=0. cmovae would move f to m.
	ucomisd	%xmm1, %xmm7
	cmovae	%xmm1, %xmm7			# if m > f, m = f

	# Next ii
	addq	$1, %rcx
	cmpq	%rax, %rcx
	jle	.Linner		# continue if ii <= i (we need ii up to i+1, so ii < i+1)

	# Store m to flat[i]
	movsd	%xmm7, 0(%r14, %rax, 8)

	incq	%rax
	jmp	.Louter

.Ldone:
	popl	%r11
	popl	%r10
	popl	%r9
	popl	%r8
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	ret

	.size spark_flattening, .-spark_flattening
	.section .note.GNU-stack,"",@progbits
