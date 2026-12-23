	.section .rodata
	.p2align 3
.LC_one:
	.double 1.0
.LC_eps:
	.double 1.0e-36
.LC_13_12:
	.double 1.0833333333333333
.LC_quarter:
	.double 0.25
.LC_three:
	.double 3.0
.LC_four:
	.double 4.0
.LC_five:
	.double 5.0
.LC_seven:
	.double 7.0
.LC_eleven:
	.double 11.0
.LC_sixth:
	.double 0.16666666666666666
.LC_d01:
	.double 0.1
.LC_d03:
	.double 0.3
.LC_d06:
	.double 0.6
	.p2align 4
.LC_absmask:
	.quad 0x7fffffffffffffff
	.quad 0xffffffffffffffff

	.text
	.p2align 4
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	# Arguments:
	#   rdi   = n, also used as the cell counter
	#   rsi   = q
	#   rdx   = flat
	#   xmm0  = smalldens
	#   xmm1  = smallpres
	#   rcx   = qm
	#   r8    = qp

	subq $16, %rsp
	movsd %xmm0, (%rsp)
	movsd %xmm1, 8(%rsp)

	# r10 points at variable 0 of cell i (s2).
	leaq 112(%rsi), %r10
	movq %rcx, %r11

.Lcell_loop:
	# xmm15 = f, xmm14 = 1-f.
	movsd (%rdx), %xmm15
	movsd .LC_one(%rip), %xmm14
	subsd %xmm15, %xmm14

	xorl %eax, %eax                 # byte offset of variable v

.Lvariable_loop:
	# Load s0 through s4.
	movsd -112(%r10,%rax), %xmm0
	movsd  -56(%r10,%rax), %xmm1
	movsd    0(%r10,%rax), %xmm2
	movsd   56(%r10,%rax), %xmm3
	movsd  112(%r10,%rax), %xmm4

	# b1 = 13/12*(s0-2*s1+s2)^2
	#      + 1/4*(s0-4*s1+3*s2)^2
	movapd %xmm0, %xmm5
	movapd %xmm1, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm5
	addsd %xmm2, %xmm5
	mulsd %xmm5, %xmm5
	mulsd .LC_13_12(%rip), %xmm5

	movapd %xmm0, %xmm8
	movapd %xmm1, %xmm9
	mulsd .LC_four(%rip), %xmm9
	subsd %xmm9, %xmm8
	movapd %xmm2, %xmm9
	mulsd .LC_three(%rip), %xmm9
	addsd %xmm9, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .LC_quarter(%rip), %xmm8
	addsd %xmm8, %xmm5

	# b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
	movapd %xmm1, %xmm6
	movapd %xmm2, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm6
	addsd %xmm3, %xmm6
	mulsd %xmm6, %xmm6
	mulsd .LC_13_12(%rip), %xmm6

	movapd %xmm1, %xmm8
	subsd %xmm3, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .LC_quarter(%rip), %xmm8
	addsd %xmm8, %xmm6

	# b3 = 13/12*(s2-2*s3+s4)^2
	#      + 1/4*(3*s2-4*s3+s4)^2
	movapd %xmm2, %xmm7
	movapd %xmm3, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm4, %xmm7
	mulsd %xmm7, %xmm7
	mulsd .LC_13_12(%rip), %xmm7

	movapd %xmm2, %xmm8
	mulsd .LC_three(%rip), %xmm8
	movapd %xmm3, %xmm9
	mulsd .LC_four(%rip), %xmm9
	subsd %xmm9, %xmm8
	addsd %xmm4, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .LC_quarter(%rip), %xmm8
	addsd %xmm8, %xmm7

	# xmm8 = tau = abs(b1-b3).
	movapd %xmm5, %xmm8
	subsd %xmm7, %xmm8
	andpd .LC_absmask(%rip), %xmm8

	# Form b_k+epsilon, then xmm9/xmm10/xmm11 = c1/c2/c3.
	addsd .LC_eps(%rip), %xmm5
	addsd .LC_eps(%rip), %xmm6
	addsd .LC_eps(%rip), %xmm7

	movapd %xmm8, %xmm9
	divsd %xmm5, %xmm9
	addsd .LC_one(%rip), %xmm9

	movapd %xmm8, %xmm10
	divsd %xmm6, %xmm10
	addsd .LC_one(%rip), %xmm10

	movapd %xmm8, %xmm11
	divsd %xmm7, %xmm11
	addsd .LC_one(%rip), %xmm11

	# Right-face weights: d = (0.1, 0.6, 0.3).
	movapd %xmm9, %xmm5
	mulsd .LC_d01(%rip), %xmm5
	movapd %xmm10, %xmm6
	mulsd .LC_d06(%rip), %xmm6
	movapd %xmm11, %xmm7
	mulsd .LC_d03(%rip), %xmm7

	movapd %xmm5, %xmm12
	addsd %xmm6, %xmm12
	addsd %xmm7, %xmm12
	divsd %xmm12, %xmm5
	divsd %xmm12, %xmm6
	divsd %xmm12, %xmm7

	# r = w1*(2*s0-7*s1+11*s2)/6.
	movapd %xmm0, %xmm8
	addsd %xmm8, %xmm8
	movapd %xmm1, %xmm12
	mulsd .LC_seven(%rip), %xmm12
	subsd %xmm12, %xmm8
	movapd %xmm2, %xmm12
	mulsd .LC_eleven(%rip), %xmm12
	addsd %xmm12, %xmm8
	mulsd .LC_sixth(%rip), %xmm8
	mulsd %xmm5, %xmm8

	# Add w2*(-s1+5*s2+2*s3)/6.
	movapd %xmm2, %xmm12
	mulsd .LC_five(%rip), %xmm12
	movapd %xmm3, %xmm13
	addsd %xmm13, %xmm13
	addsd %xmm13, %xmm12
	subsd %xmm1, %xmm12
	mulsd .LC_sixth(%rip), %xmm12
	mulsd %xmm6, %xmm12
	addsd %xmm12, %xmm8

	# Add w3*(2*s2+5*s3-s4)/6.
	movapd %xmm2, %xmm12
	addsd %xmm12, %xmm12
	movapd %xmm3, %xmm13
	mulsd .LC_five(%rip), %xmm13
	addsd %xmm13, %xmm12
	subsd %xmm4, %xmm12
	mulsd .LC_sixth(%rip), %xmm12
	mulsd %xmm7, %xmm12
	addsd %xmm12, %xmm8

	# Left-face weights: d = (0.3, 0.6, 0.1).
	mulsd .LC_d03(%rip), %xmm9
	mulsd .LC_d06(%rip), %xmm10
	mulsd .LC_d01(%rip), %xmm11

	movapd %xmm9, %xmm12
	addsd %xmm10, %xmm12
	addsd %xmm11, %xmm12
	divsd %xmm12, %xmm9
	divsd %xmm12, %xmm10
	divsd %xmm12, %xmm11

	# l = w1*(-s0+5*s1+2*s2)/6.
	movapd %xmm1, %xmm5
	mulsd .LC_five(%rip), %xmm5
	movapd %xmm2, %xmm6
	addsd %xmm6, %xmm6
	addsd %xmm6, %xmm5
	subsd %xmm0, %xmm5
	mulsd .LC_sixth(%rip), %xmm5
	mulsd %xmm9, %xmm5

	# Add w2*(2*s1+5*s2-s3)/6.
	movapd %xmm1, %xmm6
	addsd %xmm6, %xmm6
	movapd %xmm2, %xmm7
	mulsd .LC_five(%rip), %xmm7
	addsd %xmm7, %xmm6
	subsd %xmm3, %xmm6
	mulsd .LC_sixth(%rip), %xmm6
	mulsd %xmm10, %xmm6
	addsd %xmm6, %xmm5

	# Add w3*(11*s2-7*s3+2*s4)/6.
	movapd %xmm2, %xmm6
	mulsd .LC_eleven(%rip), %xmm6
	movapd %xmm3, %xmm7
	mulsd .LC_seven(%rip), %xmm7
	subsd %xmm7, %xmm6
	movapd %xmm4, %xmm7
	addsd %xmm7, %xmm7
	addsd %xmm7, %xmm6
	mulsd .LC_sixth(%rip), %xmm6
	mulsd %xmm11, %xmm6
	addsd %xmm6, %xmm5

	# Blend both reconstructions with s2.
	mulsd %xmm15, %xmm8
	movapd %xmm2, %xmm6
	mulsd %xmm14, %xmm6
	addsd %xmm6, %xmm8

	mulsd %xmm15, %xmm5
	movapd %xmm2, %xmm6
	mulsd %xmm14, %xmm6
	addsd %xmm6, %xmm5

	# If (r-s2)*(s2-l) <= 0, use s2 for both faces.
	movapd %xmm8, %xmm6
	subsd %xmm2, %xmm6
	movapd %xmm2, %xmm7
	subsd %xmm5, %xmm7
	mulsd %xmm7, %xmm6
	xorpd %xmm7, %xmm7
	ucomisd %xmm7, %xmm6
	ja .Lstore_faces                # ordered product > 0
	jp .Lstore_faces                # NaN: comparison <= 0 is false
	movapd %xmm2, %xmm8
	movapd %xmm2, %xmm5

.Lstore_faces:
	movsd %xmm8, (%r8,%rax)         # qp[7*i+v]
	movsd %xmm5, (%r11,%rax)        # qm[7*i+v]

	addq $8, %rax
	cmpq $56, %rax
	jne .Lvariable_loop

	# Clamp density and pressure at both faces.
	movsd (%r11), %xmm0
	maxsd (%rsp), %xmm0
	movsd %xmm0, (%r11)

	movsd (%r8), %xmm0
	maxsd (%rsp), %xmm0
	movsd %xmm0, (%r8)

	movsd 32(%r11), %xmm0
	maxsd 8(%rsp), %xmm0
	movsd %xmm0, 32(%r11)

	movsd 32(%r8), %xmm0
	maxsd 8(%rsp), %xmm0
	movsd %xmm0, 32(%r8)

	addq $56, %r10
	addq $56, %r11
	addq $56, %r8
	addq $8, %rdx
	decq %rdi
	jne .Lcell_loop

	addq $16, %rsp
	ret
	.size spark_weno, .-spark_weno

	.section .note.GNU-stack,"",@progbits
