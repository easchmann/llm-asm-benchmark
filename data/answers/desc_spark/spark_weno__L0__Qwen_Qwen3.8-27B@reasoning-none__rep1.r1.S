	.text
	.globl spark_weno
	.type spark_weno, @function

	# double constants
	.section .rodata
.LC_2_0:	.quad 2.0
.LC_4_0:	.quad 4.0
.LC_3_0:	.quad 3.0
.LC_1_0833333333333333:	.quad 1.08333333333333333333
.LC_0_25:	.quad 0.25
.LC_1_0:	.quad 1.0
.LC_1_0e_36:	.quad 1.0e-36
.LC_0_1:	.quad 0.1
.LC_0_6:	.quad 0.6
.LC_0_3:	.quad 0.3
.LC_0_3333333333333333:	.quad 0.33333333333333333333
.LC_1_16666666666666666:	.quad 1.16666666666666666667
.LC_1_8333333333333333333:	.quad 1.83333333333333333333
.LC_0_16666666666666666667:	.quad 0.16666666666666666667
.LC_0_83333333333333333333:	.quad 0.83333333333333333333
.LC_0_0:	.quad 0.0
.LC_neg_mask:	.quad 0x8000000000000000
	.previous

spark_weno:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	subq    $352, %rsp

	# Save parameters
	movq    %rdi, 288(%rsp)   # n
	movq    %rsi, 296(%rsp)   # q
	movq    %rdx, 304(%rsp)   # flat
	movsd   %xmm0, 312(%rsp) # smalldens
	movsd   %xmm1, 320(%rsp) # smallpres
	movq    %rcx, 328(%rsp)   # qm
	movq    %r8,  336(%rsp)   # qp

	movq    288(%rsp), %r14    # n
	movq    296(%rsp), %r15    # q
	movq    304(%rsp), %r12    # flat
	movq    328(%rsp), %rbx    # qm
	movq    336(%rsp), %r8     # qp

	movq    $0, %r13
	movq    %r14, %rax

.Louter:
	cmpq    %rax, %r13
	je      .Ldone

	movq    %r13, %rax
	shlq    $3, %rax
	addq    %r12, %rax
	movsd   (%rax), %xmm0      # f = flat[i]

	# Compute base address for q: q + 7*(i-2+2)*8 = q + 56*i + 112
	movq    %r13, %rax
	imulq   $56, %rax
	addq    %r15, %rax
	addq    $112, %rax
	movq    %rax, 0(%rsp)      # base = &Q(i, 0) = q + 56*(i+2)

	movq    $0, %r11
	movq    $7, %rcx

.Linner:
	cmpq    %rcx, %r11
	je      .Linner_done

	movq    %r11, %rdx
	shlq    $3, %rdx
	movq    0(%rsp), %rax

	# Load s0..s4
	movsd   -112(%rax,%rdx), %xmm1   # s0 = Q(i-2, v)
	movsd   -56(%rax,%rdx), %xmm2    # s1 = Q(i-1, v)
	movsd   0(%rax,%rdx), %xmm3      # s2 = Q(i, v)
	movsd   56(%rax,%rdx), %xmm4     # s3 = Q(i+1, v)
	movsd   112(%rax,%rdx), %xmm5    # s4 = Q(i+2, v)

	# b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2
	movsd   %xmm1, %xmm9
	movsd   %xmm2, %xmm10
	movsd   .LC_2_0(%rip), %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm3, %xmm9
	movsd   %xmm9, 8(%rsp)   # t1

	movsd   %xmm1, %xmm9
	movsd   %xmm2, %xmm10
	movsd   .LC_4_0(%rip), %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm3, %xmm10
	movsd   .LC_3_0(%rip), %xmm11
	mulsd   %xmm11, %xmm10
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 16(%rsp)  # u1

	movsd   8(%rsp), %xmm9
	mulsd   %xmm9, %xmm9
	movsd   16(%rsp), %xmm10
	mulsd   %xmm10, %xmm10
	movsd   .LC_1_0833333333333333(%rip), %xmm11
	mulsd   %xmm9, %xmm11
	movsd   .LC_0_25(%rip), %xmm9
	mulsd   %xmm9, %xmm10
	addsd   %xmm10, %xmm11
	movsd   %xmm11, 24(%rsp)  # b1

	# b2: t = s1 - 2*s2 + s3, u = s1 - s3
	movsd   %xmm2, %xmm9
	movsd   %xmm3, %xmm10
	movsd   .LC_2_0(%rip), %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm4, %xmm9
	movsd   %xmm9, 32(%rsp)   # t2

	movsd   %xmm2, %xmm9
	subsd   %xmm4, %xmm9
	movsd   %xmm9, 40(%rsp)   # u2

	movsd   32(%rsp), %xmm9
	mulsd   %xmm9, %xmm9
	movsd   40(%rsp), %xmm10
	mulsd   %xmm10, %xmm10
	movsd   .LC_1_0833333333333333(%rip), %xmm11
	mulsd   %xmm9, %xmm11
	movsd   .LC_0_25(%rip), %xmm9
	mulsd   %xmm9, %xmm10
	addsd   %xmm10, %xmm11
	movsd   %xmm11, 48(%rsp)  # b2

	# b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4
	movsd   %xmm3, %xmm9
	movsd   %xmm4, %xmm10
	movsd   .LC_2_0(%rip), %xmm11
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm5, %xmm9
	movsd   %xmm9, 56(%rsp)   # t3

	movsd   %xmm3, %xmm9
	movsd   .LC_3_0(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm4, %xmm11
	movsd   .LC_4_0(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	addsd   %xmm5, %xmm9
	movsd   %xmm9, 64(%rsp)   # u3

	movsd   56(%rsp), %xmm9
	mulsd   %xmm9, %xmm9
	movsd   64(%rsp), %xmm10
	mulsd   %xmm10, %xmm10
	movsd   .LC_1_0833333333333333(%rip), %xmm11
	mulsd   %xmm9, %xmm11
	movsd   .LC_0_25(%rip), %xmm9
	mulsd   %xmm9, %xmm10
	addsd   %xmm10, %xmm11
	movsd   %xmm11, 72(%rsp)  # b3

	# tau = |b1 - b3|
	movsd   24(%rsp), %xmm9
	movsd   72(%rsp), %xmm10
	subsd   %xmm10, %xmm9
	movsd   .LC_neg_mask(%rip), %xmm10
	andpd   %xmm10, %xmm10   # this is wrong, need to handle sign
	# Better: use xor with sign bit if negative
	movsd   24(%rsp), %xmm9
	movsd   72(%rsp), %xmm10
	subsd   %xmm10, %xmm9
	# Check if negative: compare with 0
	movsd   .LC_0_0(%rip), %xmm10
	ucomisd %xmm10, %xmm9
	jnl     .Ltau_pos
	movsd   24(%rsp), %xmm9
	movsd   72(%rsp), %xmm10
	subsd   %xmm9, %xmm10
	movsd   %xmm10, %xmm9
.Ltau_pos:
	movsd   %xmm9, 80(%rsp)  # tau

	# b1' = 1 + tau / (b1 + 1e-36)
	movsd   24(%rsp), %xmm9
	movsd   .LC_1_0e_36(%rip), %xmm10
	addsd   %xmm10, %xmm9
	movsd   80(%rsp), %xmm10
	divsd   %xmm9, %xmm10
	movsd   .LC_1_0(%rip), %xmm9
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 88(%rsp)

	# b2' = 1 + tau / (b2 + 1e-36)
	movsd   48(%rsp), %xmm9
	movsd   .LC_1_0e_36(%rip), %xmm10
	addsd   %xmm10, %xmm9
	movsd   80(%rsp), %xmm10
	divsd   %xmm9, %xmm10
	movsd   .LC_1_0(%rip), %xmm9
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 96(%rsp)

	# b3' = 1 + tau / (b3 + 1e-36)
	movsd   72(%rsp), %xmm9
	movsd   .LC_1_0e_36(%rip), %xmm10
	addsd   %xmm10, %xmm9
	movsd   80(%rsp), %xmm10
	divsd   %xmm9, %xmm10
	movsd   .LC_1_0(%rip), %xmm9
	addsd   %xmm10, %xmm9
	movsd   %xmm9, 104(%rsp)

	# up coefficients: a1 = 0.1*b1', a2 = 0.6*b2', a3 = 0.3*b3'
	movsd   88(%rsp), %xmm9
	movsd   .LC_0_1(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 112(%rsp)

	movsd   96(%rsp), %xmm9
	movsd   .LC_0_6(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 120(%rsp)

	movsd   104(%rsp), %xmm9
	movsd   .LC_0_3(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 128(%rsp)

	# inv = 1 / (a1 + a2 + a3)
	movsd   112(%rsp), %xmm9
	addsd   120(%rsp), %xmm9
	addsd   128(%rsp), %xmm9
	movsd   .LC_1_0(%rip), %xmm10
	divsd   %xmm9, %xmm10
	movsd   %xmm10, 136(%rsp)

	# up = inv * [a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + a3*(2/6*s2 + 5/6*s3 - 1/6*s4)]
	# Term 1: 2/6*s0 - 7/6*s1 + 11/6*s2
	movsd   %xmm1, %xmm9
	movsd   .LC_0_3333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm2, %xmm11
	movsd   .LC_1_16666666666666666(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm3, %xmm11
	movsd   .LC_1_8333333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 144(%rsp)

	# Term 2: -1/6*s1 + 5/6*s2 + 2/6*s3
	movsd   %xmm2, %xmm9
	movsd   .LC_0_16666666666666666667(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   .LC_neg_mask(%rip), %xmm10
	andpd   %xmm10, %xmm10   # This is still wrong
	# Need to negate: use mulsd with -1
	movsd   %xmm2, %xmm9
	movsd   .LC_0_16666666666666666667(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   .LC_1_0(%rip), %xmm10
	negsd   %xmm10, %xmm10   # -1.0
	mulsd   %xmm10, %xmm9     # now -s1/6
	movsd   %xmm3, %xmm11
	movsd   .LC_0_83333333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm4, %xmm11
	movsd   .LC_0_3333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 152(%rsp)

	# Term 3: 2/6*s2 + 5/6*s3 - 1/6*s4
	movsd   %xmm3, %xmm9
	movsd   .LC_0_3333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm4, %xmm11
	movsd   .LC_0_83333333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm5, %xmm11
	movsd   .LC_0_16666666666666666667(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	movsd   .LC_1_0(%rip), %xmm10
	negsd   %xmm10, %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm9, 160(%rsp)

	# up = inv * (a1*term1 + a2*term2 + a3*term3)
	movsd   112(%rsp), %xmm9
	mulsd   144(%rsp), %xmm9
	movsd   120(%rsp), %xmm10
	mulsd   152(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   128(%rsp), %xmm10
	mulsd   160(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   136(%rsp), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 168(%rsp)

	# up = f * up + (1 - f) * s2
	movsd   %xmm0, %xmm10
	mulsd   %xmm9, %xmm10
	movsd   %xmm3, %xmm11
	subsd   %xmm0, %xmm11
	mulsd   %xmm11, %xmm10
	addsd   %xmm9, %xmm10   # Wait, this is wrong. up = f*up + (1-f)*s2
	# Let me redo: 
	movsd   %xmm0, %xmm10
	mulsd   168(%rsp), %xmm10   # f * up
	movsd   .LC_1_0(%rip), %xmm11
	subsd   %xmm0, %xmm11        # 1 - f
	mulsd   %xmm3, %xmm11         # (1-f) * s2
	addsd   %xmm11, %xmm10        # f*up + (1-f)*s2
	movsd   %xmm10, 176(%rsp)    # up

	# um coefficients: a1 = 0.3*b1', a2 = 0.6*b2', a3 = 0.1*b3'
	movsd   88(%rsp), %xmm9
	movsd   .LC_0_3(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 184(%rsp)

	movsd   96(%rsp), %xmm9
	movsd   .LC_0_6(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 192(%rsp)

	movsd   104(%rsp), %xmm9
	movsd   .LC_0_1(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 200(%rsp)

	# inv_um = 1 / (a1 + a2 + a3)
	movsd   184(%rsp), %xmm9
	addsd   192(%rsp), %xmm9
	addsd   200(%rsp), %xmm9
	movsd   .LC_1_0(%rip), %xmm10
	divsd   %xmm9, %xmm10
	movsd   %xmm10, 208(%rsp)

	# um = inv_um * [a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + a3*(11/6*s2 - 7/6*s3 + 2/6*s4)]
	# Term 1: -1/6*s0 + 5/6*s1 + 2/6*s2
	movsd   %xmm1, %xmm9
	movsd   .LC_0_16666666666666666667(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   .LC_1_0(%rip), %xmm10
	negsd   %xmm10, %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm2, %xmm11
	movsd   .LC_0_83333333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm3, %xmm11
	movsd   .LC_0_3333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 216(%rsp)

	# Term 2: 2/6*s1 + 5/6*s2 - 1/6*s3
	movsd   %xmm2, %xmm9
	movsd   .LC_0_3333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm3, %xmm11
	movsd   .LC_0_83333333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm4, %xmm11
	movsd   .LC_0_16666666666666666667(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	movsd   .LC_1_0(%rip), %xmm10
	negsd   %xmm10, %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm9, 224(%rsp)

	# Term 3: 11/6*s2 - 7/6*s3 + 2/6*s4
	movsd   %xmm3, %xmm9
	movsd   .LC_1_8333333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm4, %xmm11
	movsd   .LC_1_16666666666666666(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	subsd   %xmm11, %xmm9
	movsd   %xmm5, %xmm11
	movsd   .LC_0_3333333333333333(%rip), %xmm10
	mulsd   %xmm10, %xmm11
	addsd   %xmm11, %xmm9
	movsd   %xmm9, 232(%rsp)

	# um = inv_um * (a1*term1 + a2*term2 + a3*term3)
	movsd   184(%rsp), %xmm9
	mulsd   216(%rsp), %xmm9
	movsd   192(%rsp), %xmm10
	mulsd   224(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   200(%rsp), %xmm10
	mulsd   232(%rsp), %xmm10
	addsd   %xmm10, %xmm9
	movsd   208(%rsp), %xmm10
	mulsd   %xmm10, %xmm9
	movsd   %xmm9, 240(%rsp)

	# um = f * um + (1 - f) * s2
	movsd   %xmm0, %xmm10
	mulsd   240(%rsp), %xmm10
	movsd   .LC_1_0(%rip), %xmm11
	subsd   %xmm0, %xmm11
	mulsd   %xmm3, %xmm11
	addsd   %xmm11, %xmm10
	movsd   %xmm10, 248(%rsp)

	# Limiting: if (up - s2) * (s2 - um) <= 0, then up = s2, um = s2
	movsd   176(%rsp), %xmm9
	subsd   %xmm3, %xmm9           # up - s2
	movsd   %xmm3, %xmm10
	movsd   248(%rsp), %xmm11
	subsd   %xmm11, %xmm10         # s2 - um
	mulsd   %xmm10, %xmm9          # (up - s2) * (s2 - um)
	movsd   .LC_0_0(%rip), %xmm10
	ucomisd %xmm10, %xmm9
	jle     .Lno_lim
	movsd   %xmm3, 176(%rsp)
	movsd   %xmm3, 248(%rsp)
.Lno_lim:

	# Store qp[7*i + v] = up
	movq    %r13, %rax
	shlq    $3, %rax
	movq    %r11, %rcx
	shlq    $3, %rcx
	addq    %rax, %rcx
	addq    %r8, %rcx
	movsd   176(%rsp), (%rcx)

	# Store qm[7*i + v] = um
	movq    %r13, %rax
	shlq    $3, %rax
	movq    %r11, %rcx
	shlq    $3, %rcx
	addq    %rax, %rcx
	addq    %rbx, %rcx
	movsd   248(%rsp), (%rcx)

	addq    $1, %r11
	jmp     .Linner

.Linner_done:
	# Apply density and pressure floors
	movq    %r13, %rax
	shlq    $3, %rax
	addq    %r8, %rax
	movsd   320(%rsp), %xmm0   # smallpres
	movsd   312(%rsp), %xmm1   # smalldens
	# qp density
	movsd   (%rax), %xmm2
	comisd  %xmm1, %xmm2
	jge     .Ld1
	movsd   %xmm1, (%rax)
.Ld1:
	# qp pressure
	movsd   40(%rax), %xmm2
	comisd  %xmm0, %xmm2
	jge     .Ld2
	movsd   %xmm0, 40(%rax)
.Ld2:
	# qm density
	movq    %r13, %rax
	shlq    $3, %rax
	addq    %rbx, %rax
	movsd   (%rax), %xmm2
	comisd  %xmm1, %xmm2
	jge     .Ld3
	movsd   %xmm1, (%rax)
.Ld3:
	# qm pressure
	movsd   40(%rax), %xmm2
	comisd  %xmm0, %xmm2
	jge     .Ld4
	movsd   %xmm0, 40(%rax)
.Ld4:
	addq    $1, %r13
	jmp     .Louter

.Ldone:
	addq    $352, %rsp
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
	.size spark_weno, .-spark_weno
	.section .note.GNU-stack,"",@progbits
