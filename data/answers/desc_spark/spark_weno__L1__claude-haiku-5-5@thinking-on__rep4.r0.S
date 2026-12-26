# spark_weno: WENO-style reconstruction (see task description)
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# SysV ABI:  rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
#            rcx=qm, r8=qp
#
# Register use inside the loops:
#   r12  remaining cell count
#   r15  q + 56*i      (points at cell i-2)
#   r14  flat + 8*i
#   r10  qm + 56*i
#   r11  qp + 56*i
#   rax  byte offset 8*v of the current variable (0..48)
#
# Stack frame (80 bytes):
#   0(%rsp)   f
#   8(%rsp)   1 - f
#   16+8*v    clamp floor for variable v
#             (smalldens for v=0, smallpres for v=4, -inf otherwise)

	.text
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	pushq	%r12
	pushq	%r14
	pushq	%r15
	subq	$80, %rsp

	movq	%rdi, %r12
	movq	%rsi, %r15
	movq	%rdx, %r14
	movq	%rcx, %r10
	movq	%r8,  %r11

	# clamp floors
	movsd	%xmm0, 16(%rsp)          # v=0 density
	movsd	%xmm1, 48(%rsp)         # v=4 pressure
	movsd	.LC_NEGINF(%rip), %xmm2
	movsd	%xmm2, 24(%rsp)         # v=1
	movsd	%xmm2, 32(%rsp)         # v=2
	movsd	%xmm2, 40(%rsp)         # v=3
	movsd	%xmm2, 56(%rsp)         # v=5
	movsd	%xmm2, 64(%rsp)         # v=6

	testq	%r12, %r12
	jle	.Ldone

.Lcell:
	# f and 1-f for this cell
	movsd	(%r14), %xmm0
	movsd	%xmm0, 0(%rsp)
	movsd	.LC_ONE(%rip), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, 8(%rsp)

	xorl	%eax, %eax

.Lvar:
	# s0..s4 = variable v of cells i-2 .. i+2
	movsd	0(%r15,%rax), %xmm0
	movsd	56(%r15,%rax), %xmm1
	movsd	112(%r15,%rax), %xmm2
	movsd	168(%r15,%rax), %xmm3
	movsd	224(%r15,%rax), %xmm4

	# ---- b1 ----
	# A1 = s0 - 2 s1 + s2   (xmm6)
	movapd	%xmm1, %xmm5
	mulsd	.LC_2(%rip), %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	# B1 = s0 - 4 s1 + 3 s2 (xmm8)
	movapd	%xmm1, %xmm7
	mulsd	.LC_4(%rip), %xmm7
	movapd	%xmm0, %xmm8
	subsd	%xmm7, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	.LC_3(%rip), %xmm9
	addsd	%xmm9, %xmm8
	# b1 = 13/12 A1^2 + 1/4 B1^2   (xmm6)
	mulsd	%xmm6, %xmm6
	mulsd	.LC_1312(%rip), %xmm6
	mulsd	%xmm8, %xmm8
	mulsd	.LC_025(%rip), %xmm8
	addsd	%xmm8, %xmm6

	# ---- b2 ----
	# A2 = s1 - 2 s2 + s3   (xmm8)
	movapd	%xmm2, %xmm7
	mulsd	.LC_2(%rip), %xmm7
	movapd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm3, %xmm8
	# D2 = s1 - s3          (xmm9)
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9
	# b2 = 13/12 A2^2 + 1/4 D2^2   (xmm8)
	mulsd	%xmm8, %xmm8
	mulsd	.LC_1312(%rip), %xmm8
	mulsd	%xmm9, %xmm9
	mulsd	.LC_025(%rip), %xmm9
	addsd	%xmm9, %xmm8

	# ---- b3 ----
	# A3 = s2 - 2 s3 + s4   (xmm10)
	movapd	%xmm3, %xmm9
	mulsd	.LC_2(%rip), %xmm9
	movapd	%xmm2, %xmm10
	subsd	%xmm9, %xmm10
	addsd	%xmm4, %xmm10
	# B3 = 3 s2 - 4 s3 + s4 (xmm12)
	movapd	%xmm3, %xmm11
	mulsd	.LC_4(%rip), %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.LC_3(%rip), %xmm12
	subsd	%xmm11, %xmm12
	addsd	%xmm4, %xmm12
	# b3 = 13/12 A3^2 + 1/4 B3^2   (xmm10)
	mulsd	%xmm10, %xmm10
	mulsd	.LC_1312(%rip), %xmm10
	mulsd	%xmm12, %xmm12
	mulsd	.LC_025(%rip), %xmm12
	addsd	%xmm12, %xmm10

	# tau = |b1 - b3|   (xmm11)
	movapd	%xmm6, %xmm11
	subsd	%xmm10, %xmm11
	andpd	.LC_ABS(%rip), %xmm11

	# c1 = 1 + tau/(b1+eps) -> xmm13
	movapd	%xmm6, %xmm12
	addsd	.LC_EPS(%rip), %xmm12
	movapd	%xmm11, %xmm13
	divsd	%xmm12, %xmm13
	addsd	.LC_ONE(%rip), %xmm13
	# c2 -> xmm14
	movapd	%xmm8, %xmm12
	addsd	.LC_EPS(%rip), %xmm12
	movapd	%xmm11, %xmm14
	divsd	%xmm12, %xmm14
	addsd	.LC_ONE(%rip), %xmm14
	# c3 -> xmm15
	movapd	%xmm10, %xmm12
	addsd	.LC_EPS(%rip), %xmm12
	movapd	%xmm11, %xmm15
	divsd	%xmm12, %xmm15
	addsd	.LC_ONE(%rip), %xmm15

	# ---- right face: weights d = (0.1, 0.6, 0.3) ----
	movapd	%xmm13, %xmm5
	mulsd	.LC_01(%rip), %xmm5          # a1
	movapd	%xmm14, %xmm6
	mulsd	.LC_06(%rip), %xmm6          # a2
	movapd	%xmm15, %xmm7
	mulsd	.LC_03(%rip), %xmm7          # a3
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5                 # w1
	divsd	%xmm8, %xmm6                 # w2
	divsd	%xmm8, %xmm7                 # w3

	# P1R = 2 s0 - 7 s1 + 11 s2   (xmm9)
	movapd	%xmm0, %xmm9
	mulsd	.LC_2(%rip), %xmm9
	movapd	%xmm1, %xmm10
	mulsd	.LC_7(%rip), %xmm10
	subsd	%xmm10, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LC_11(%rip), %xmm10
	addsd	%xmm10, %xmm9
	# P2R = -s1 + 5 s2 + 2 s3   (xmm10)
	movapd	%xmm2, %xmm10
	mulsd	.LC_5(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.LC_2(%rip), %xmm11
	addsd	%xmm11, %xmm10
	subsd	%xmm1, %xmm10
	# P3R = 2 s2 + 5 s3 - s4   (xmm11)
	movapd	%xmm2, %xmm11
	mulsd	.LC_2(%rip), %xmm11
	movapd	%xmm3, %xmm12
	mulsd	.LC_5(%rip), %xmm12
	addsd	%xmm12, %xmm11
	subsd	%xmm4, %xmm11

	mulsd	%xmm5, %xmm9
	mulsd	%xmm6, %xmm10
	mulsd	%xmm7, %xmm11
	addsd	%xmm10, %xmm9
	addsd	%xmm11, %xmm9
	divsd	.LC_6(%rip), %xmm9           # r (xmm9)

	# ---- left face: weights d = (0.3, 0.6, 0.1) ----
	movapd	%xmm13, %xmm5
	mulsd	.LC_03(%rip), %xmm5          # a1
	movapd	%xmm14, %xmm6
	mulsd	.LC_06(%rip), %xmm6          # a2
	movapd	%xmm15, %xmm7
	mulsd	.LC_01(%rip), %xmm7          # a3
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5                 # w1
	divsd	%xmm8, %xmm6                 # w2
	divsd	%xmm8, %xmm7                 # w3

	# L1 = -s0 + 5 s1 + 2 s2   (xmm10)
	movapd	%xmm1, %xmm10
	mulsd	.LC_5(%rip), %xmm10
	movapd	%xmm2, %xmm11
	mulsd	.LC_2(%rip), %xmm11
	addsd	%xmm11, %xmm10
	subsd	%xmm0, %xmm10
	# L2 = 2 s1 + 5 s2 - s3   (xmm11)
	movapd	%xmm1, %xmm11
	mulsd	.LC_2(%rip), %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.LC_5(%rip), %xmm12
	addsd	%xmm12, %xmm11
	subsd	%xmm3, %xmm11
	# L3 = 11 s2 - 7 s3 + 2 s4   (xmm12)
	movapd	%xmm2, %xmm12
	mulsd	.LC_11(%rip), %xmm12
	movapd	%xmm3, %xmm8
	mulsd	.LC_7(%rip), %xmm8
	subsd	%xmm8, %xmm12
	movapd	%xmm4, %xmm8
	mulsd	.LC_2(%rip), %xmm8
	addsd	%xmm8, %xmm12

	mulsd	%xmm5, %xmm10
	mulsd	%xmm6, %xmm11
	mulsd	%xmm7, %xmm12
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	divsd	.LC_6(%rip), %xmm10          # l (xmm10)

	# ---- blend with f: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2 ----
	mulsd	0(%rsp), %xmm9
	movapd	%xmm2, %xmm11
	mulsd	8(%rsp), %xmm11
	addsd	%xmm11, %xmm9

	mulsd	0(%rsp), %xmm10
	movapd	%xmm2, %xmm11
	mulsd	8(%rsp), %xmm11
	addsd	%xmm11, %xmm10

	# ---- monotonicity check: if (r-s2)*(s2-l) <= 0 then r = l = s2 ----
	movapd	%xmm9, %xmm11
	subsd	%xmm2, %xmm11                # r - s2
	movapd	%xmm2, %xmm12
	subsd	%xmm10, %xmm12               # s2 - l
	mulsd	%xmm12, %xmm11
	xorpd	%xmm13, %xmm13
	ucomisd	%xmm11, %xmm13               # CF=1 if 0 < product (or NaN)
	jb	.Lkeep
	movapd	%xmm2, %xmm9
	movapd	%xmm2, %xmm10
.Lkeep:

	# ---- clamp density (v=0) and pressure (v=4) via floor table ----
	# floor > x ? floor : x
	movsd	16(%rsp,%rax), %xmm13
	maxsd	%xmm9, %xmm13
	movapd	%xmm13, %xmm9
	movsd	16(%rsp,%rax), %xmm13
	maxsd	%xmm10, %xmm13
	movapd	%xmm13, %xmm10

	# ---- store ----
	movsd	%xmm9, (%r11,%rax)           # qp
	movsd	%xmm10, (%r10,%rax)          # qm

	addq	$8, %rax
	cmpq	$56, %rax
	jb	.Lvar

	addq	$56, %r15
	addq	$56, %r10
	addq	$56, %r11
	addq	$8, %r14
	decq	%r12
	jnz	.Lcell

.Ldone:
	addq	$80, %rsp
	popq	%r15
	popq	%r14
	popq	%r12
	ret

	.size	spark_weno, .-spark_weno

	.section	.rodata
	.p2align 4
.LC_ABS:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LC_NEGINF:
	.quad	0xfff0000000000000
	.p2align 3
.LC_ONE:
	.double	1.0
.LC_2:
	.double	2.0
.LC_3:
	.double	3.0
.LC_4:
	.double	4.0
.LC_5:
	.double	5.0
.LC_6:
	.double	6.0
.LC_7:
	.double	7.0
.LC_11:
	.double	11.0
.LC_1312:
	.double	1.0833333333333333
.LC_025:
	.double	0.25
.LC_01:
	.double	0.1
.LC_03:
	.double	0.3
.LC_06:
	.double	0.6
.LC_EPS:
	.double	1e-36

	.section	.note.GNU-stack,"",@progbits
