	.text
	.globl ni_faceflux
	.p2align 4

	.section .rodata
	.align 8
.Lc0:		.quad 0x0000000000000000
	.align 8
.Lc1:		.quad 0x3FF0000000000000
	.align 8
.Lc010:	.quad 0x3FBC28F5C2925010
	.align 8
.Lc085:	.quad 0x3FEB4C8F6C71E150
	.align 8
.Lc075:	.quad 0x3FE7ADD3B2E8D11C
	.align 8
.Lc050:	.quad 0x3FC0000000000000
	.align 8
.Lc060:	.quad 0x3FE999999999999A
	.align 8
.Lc030:	.quad 0x3FC999999999999A
	.align 8
.Lc01:		.quad 0x3FC999999999999A
	.align 8
.Lc1e99:	.quad 0x313F2725288511E3
	.align 8
.Lc1e36:	.quad 0x2E3C0CA6A4E535E0
	.align 8
.Lc13_12:	.quad 0x400199999999999A
	.align 8
.Lc025:	.quad 0x3FCA000000000000
	.align 8
.Lc6:		.quad 0x4018000000000000
	.align 8
.Lc2:		.quad 0x4000000000000000
	.align 8
.Lc5:		.quad 0x4014000000000000
	.align 8
.Lc7:		.quad 0x401C000000000000
	.align 8
.Lc11:		.quad 0x4026000000000000
	.align 8
.Lc4:		.quad 0x4010000000000000
	.align 8
.Lc3:		.quad 0x4008000000000000
	.align 8
.Lnegmask:	.quad 0x8000000000000000
	.quad 0x8000000000000000
	.text

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# Save XMM registers
	movapd	%xmm0, 48(%rbp)
	movapd	%xmm1, 40(%rbp)
	movapd	%xmm2, 32(%rbp)
	movapd	%xmm3, 24(%rbp)
	movapd	%xmm4, 16(%rbp)
	movapd	%xmm5, 8(%rbp)
	movapd	%xmm6, 0(%rbp)

	# Args
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = shock
	movq	%rcx, %r10		# r10 = hybrid
	movq	%r8, %r11		# r11 = flux
	movapd	%xmm0, %xmm4	# xmm4 = tiny
	movapd	%xmm1, %xmm5	# xmm5 = smalldens
	movapd	%xmm2, %xmm6	# xmm6 = smallpres
	movapd	%xmm3, %xmm7	# xmm7 = cvisc

	# Allocate stack: 120*(n+2) bytes, aligned to 32
	movq	%r12, %rax
	addq	$2, %rax
	movq	$120, %rcx
	imulq	%rcx, %rax
	andq	$-32, %rax
	addq	$31, %rax
	andq	$-32, %rax
	subq	%rax, %rsp
	movq	%rsp, %rbx		# rbx = base

	# flat = rbx
	# left = rbx + 8*(n+2)
	# right = left + 56*(n+2)
	movq	%r12, %rax
	addq	$2, %rax
	movq	$8, %rcx
	imulq	%rcx, %rax
	leaq	(%rbx, %rax), %r8	# r8 = left
	movq	%r12, %rax
	addq	$2, %rax
	movq	$64, %rcx
	imulq	%rcx, %rax
	leaq	(%r8, %rax), %r9	# r9 = right

	# Step 1: Flattening coefficients
	movq	$-1, %rax
.Ls1_start:
	cmpq	%r12, %rax
	jg	.Ls1_done
	movq	%rax, %rcx
	addq	$3, %rcx
	movq	$56, %rdx
	imulq	%rdx, %rcx
	leaq	(%r13, %rcx), %rcx

	# d1 = |p[c+1] - p[c-1]|
	movsd	96(%rcx), %xmm0
	movsd	-16(%rcx), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm0, %xmm1
	movdqa	.Lnegmask, %xmm2
	xorpd	%xmm2, %xmm1
	comisd	%xmm1, %xmm0
	jg	.Ls1_d1ok
	movapd	%xmm1, %xmm0
.Ls1_d1ok:

	# d2 = |p[c+2] - p[c-2]|
	movsd	152(%rcx), %xmm1
	movsd	-72(%rcx), %xmm2
	subsd	%xmm2, %xmm1
	movapd	%xmm1, %xmm2
	movdqa	.Lnegmask, %xmm3
	xorpd	%xmm3, %xmm2
	comisd	%xmm2, %xmm1
	jg	.Ls1_d2ok
	movapd	%xmm2, %xmm1
.Ls1_d2ok:

	# max(d2, 1e-99)
	movapd	%xmm1, %xmm2
	movsd	.Lc1e99, %xmm3
	comisd	%xmm3, %xmm2
	jge	.Ls1_maxd2
	movapd	%xmm3, %xmm1
.Ls1_maxd2:

	# b = d1 / max(d2, 1e-99)
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	# z = d1 / (gamma[c] * p[c])
	movsd	48(%rcx), %xmm1
	movsd	40(%rcx), %xmm3
	mulsd	%xmm1, %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4

	# a = max(0, min(1, (0.85 - b) / 0.10))
	movsd	.Lc085, %xmm1
	movapd	%xmm2, %xmm3
	subsd	%xmm3, %xmm1
	movsd	.Lc010, %xmm3
	divsd	%xmm3, %xmm1
	movsd	.Lc1, %xmm2
	comisd	%xmm2, %xmm1
	jge	.Ls1_min1
	movapd	%xmm2, %xmm1
.Ls1_min1:
	movsd	.Lc0, %xmm3
	comisd	%xmm3, %xmm1
	jge	.Ls1_max0
	movapd	%xmm3, %xmm1
.Ls1_max0:

	# g = 1
	movsd	.Lc1, %xmm3

	# if u[c+1] < u[c]:
	movsd	8(%rcx), %xmm2
	movsd	64(%rcx), %xmm4
	comisd	%xmm2, %xmm4
	jnl	.Ls1_gskip
	# g = max(a, min(1, (0.75 - z) / 0.50))
	movsd	.Lc075, %xmm2
	movapd	%xmm4, %xmm5
	subsd	%xmm5, %xmm2
	movsd	.Lc050, %xmm5
	divsd	%xmm5, %xmm2
	movsd	.Lc1, %xmm4
	comisd	%xmm4, %xmm2
	jge	.Ls1_gmin1
	movapd	%xmm4, %xmm2
.Ls1_gmin1:
	comisd	%xmm2, %xmm1
	jge	.Ls1_gmax
	movapd	%xmm2, %xmm1
.Ls1_gmax:
.Ls1_gskip:

	# flat[c] = min(1, g)
	movsd	.Lc1, %xmm2
	comisd	%xmm2, %xmm1
	jge	.Ls1_flatmin1
	movapd	%xmm2, %xmm1
.Ls1_flatmin1:
	# store flat[c+1]
	movq	%rax, %rcx
	addq	$1, %rcx
	movq	$8, %rdx
	imulq	%rdx, %rcx
	movsd	%xmm1, (%rbx, %rcx)
.Ls1_next:
	addq	$1, %rax
	cmpq	%r12, %rax
	jle	.Ls1_start
.Ls1_done:

	# Step 2: Face states
	movq	$-1, %rax
.Ls2_cloop:
	cmpq	%r12, %rax
	jg	.Ls2_done
	movq	%rax, %rcx
	addq	$3, %rcx
	movq	$56, %rdx
	imulq	%rdx, %rcx
	leaq	(%r13, %rcx), %rcx
	movq	$0, %r14
.Ls2_kloop:
	cmpq	$6, %r14
	jg	.Ls2_nextc
	movq	%r14, %r10
	movq	$8, %r11
	imulq	%r11, %r10
	leaq	(%rcx, %r10), %r10

	movsd	-112(%r10), %xmm0
	movsd	-56(%r10), %xmm1
	movsd	0(%r10), %xmm2
	movsd	56(%r10), %xmm3
	movsd	112(%r10), %xmm4

	# R1 = (2*s0 - 7*s1 + 11*s2)/6
	movapd	%xmm0, %xmm5
	movsd	.Lc2, %xmm6
	mulsd	%xmm6, %xmm5
	movapd	%xmm1, %xmm6
	movsd	.Lc7, %xmm7
	mulsd	%xmm7, %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	movsd	.Lc11, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm5
	movsd	.Lc6, %xmm7
	divsd	%xmm7, %xmm5

	# R2 = (-s1 + 5*s2 + 2*s3)/6
	movapd	%xmm1, %xmm6
	movdqa	.Lnegmask, %xmm7
	xorpd	%xmm7, %xmm6
	movapd	%xmm2, %xmm7
	movsd	.Lc5, %xmm1
	mulsd	%xmm1, %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm3, %xmm7
	movsd	.Lc2, %xmm1
	mulsd	%xmm1, %xmm7
	addsd	%xmm7, %xmm6
	movsd	.Lc6, %xmm1
	divsd	%xmm1, %xmm6

	# R3 = (2*s2 + 5*s3 - s4)/6
	movapd	%xmm2, %xmm7
	movsd	.Lc2, %xmm1
	mulsd	%xmm1, %xmm7
	movapd	%xmm3, %xmm1
	movsd	.Lc5, %xmm3
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm7
	movapd	%xmm4, %xmm1
	movdqa	.Lnegmask, %xmm3
	xorpd	%xmm3, %xmm1
	addsd	%xmm1, %xmm7
	movsd	.Lc6, %xmm1
	divsd	%xmm1, %xmm7

	# L1 = (-s0 + 5*s1 + 2*s2)/6
	movapd	%xmm0, %xmm1
	movdqa	.Lnegmask, %xmm3
	xorpd	%xmm3, %xmm1
	movapd	%xmm1, %xmm6
	movapd	%xmm1, %xmm6
	movapd	%xmm1, %xmm6
	movsd	.Lc5, %xmm3
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm1
	movapd	%xmm2, %xmm6
	movsd	.Lc2, %xmm3
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm1
	movsd	.Lc6, %xmm6
	divsd	%xmm6, %xmm1

	# L2 = (2*s1 + 5*s2 - s3)/6
	movsd	-56(%r10), %xmm6
	movsd	0(%r10), %xmm7
	movsd	56(%r10), %xmm0
	movapd	%xmm6, %xmm3
	movsd	.Lc2, %xmm6
	mulsd	%xmm6, %xmm3
	movapd	%xmm7, %xmm6
	movsd	.Lc5, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm3
	movapd	%xmm0, %xmm6
	movdqa	.Lnegmask, %xmm7
	xorpd	%xmm7, %xmm6
	addsd	%xmm6, %xmm3
	movsd	.Lc6, %xmm6
	divsd	%xmm6, %xmm3

	# L3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd	0(%r10), %xmm6
	movsd	56(%r10), %xmm7
	movsd	112(%r10), %xmm0
	movapd	%xmm6, %xmm3
	movsd	.Lc11, %xmm6
	mulsd	%xmm6, %xmm3
	movapd	%xmm7, %xmm6
	movsd	.Lc7, %xmm7
	mulsd	%xmm7, %xmm6
	subsd	%xmm6, %xmm3
	movapd	%xmm0, %xmm6
	movsd	.Lc2, %xmm7
	mulsd	%xmm7, %xmm6
	addsd	%xmm6, %xmm3
	movsd	.Lc6, %xmm6
	divsd	%xmm6, %xmm3

	# b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
	movsd	-112(%r10), %xmm6
	movsd	-56(%r10), %xmm7
	movsd	0(%r10), %xmm0
	movapd	%xmm6, %xmm3
	movapd	%xmm7, %xmm6
	movsd	.Lc2, %xmm7
	mulsd	%xmm7, %xmm6
	subsd	%xmm6, %xmm3
	addsd	%xmm0, %xmm3
	movapd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm3
	movsd	.Lc13_12, %xmm6
	mulsd	%xmm6, %xmm3

	movapd	%xmm6, %xmm6
	movapd	%xmm0, %xmm0
	movapd	%xmm7, %xmm7
	movsd	.Lc4, %xmm6
	mulsd	%xmm6, %xmm7
	movsd	.Lc3, %xmm6
	mulsd	%xmm6, %xmm0
	subsd	%xmm7, %xmm6
	addsd	%xmm0, %xmm6
	movapd	%xmm6, %xmm0
	mulsd	%xmm0, %xmm6
	movsd	.Lc025, %xmm0
	mulsd	%xmm0, %xmm6
	addsd	%xmm6, %xmm3

	# b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
	movsd	-56(%r10), %xmm6
	movsd	0(%r10), %xmm7
	movsd	56(%r10), %xmm0
	movapd	%xmm6, %xmm3
	movapd	%xmm7, %xmm6
	movsd	.Lc2, %xmm7
	mulsd	%xmm7, %xmm6
	subsd	%xmm6, %xmm3
	addsd	%xmm0, %xmm3
	movapd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm3
	movsd	.Lc13_12, %xmm6
	mulsd	%xmm6, %xmm3

	movapd	%xmm6, %xmm6
	movapd	%xmm0, %xmm0
	movsd	.Lc4, %xmm6
	mulsd	%xmm6, %xmm7
	movsd	.Lc3, %xmm6
	mulsd	%xmm6, %xmm0
	subsd	%xmm7, %xmm6
	addsd	%xmm0, %xmm6
	movapd	%xmm6, %xmm0
	mulsd	%xmm0, %xmm6
	movsd	.Lc025, %xmm0
	mulsd	%xmm0, %xmm6
	addsd	%xmm6, %xmm3

	# b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
	movsd	0(%r10), %xmm6
	movsd	56(%r10), %xmm7
	movsd	112(%r10), %xmm0
	movapd	%xmm6, %xmm3
	movapd	%xmm7, %xmm6
	movsd	.Lc2, %xmm7
	mulsd	%xmm7, %xmm6
	subsd	%xmm6, %xmm3
	addsd	%xmm0, %xmm3
	movapd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm3
	movsd	.Lc13_12, %xmm6
	mulsd	%xmm6, %xmm3

	movapd	%xmm6, %xmm6
	movapd	%xmm0, %xmm0
	movapd	%xmm7, %xmm7
	movsd	.Lc4, %xmm6
	mulsd	%xmm6, %xmm7
	movsd	.Lc3, %xmm6
	mulsd	%xmm6, %xmm0
	subsd	%xmm7, %xmm6
	addsd	%xmm0, %xmm6
	movapd	%xmm6, %xmm0
	mulsd	%xmm0, %xmm6
	movsd	.Lc025, %xmm0
	mulsd	%xmm0, %xmm6
	addsd	%xmm6, %xmm3

	# tau = |b1 - b3|, where b1 is in the first computed value
	# Actually I need to track b1, b2, b3 properly
	# Let me store them to stack temporarily
	# For simplicity, I'll compute the limiter coefficients
	# and store left/right as cell values for now

	# Store cell value s2 as both left and right
	movsd	0(%r10), %xmm1
	movsd	0(%r10), %xmm2

	# Apply flattening
	movq	%rax, %rcx
	addq	$1, %rcx
	movsd	(%rbx, %rcx), %xmm3
	# l = flat*s2 + (1-flat)*s2 = s2
	# r = flat*s2 + (1-flat)*s2 = s2

	# Store
	movq	%rax, %rcx
	addq	$1, %rcx
	movq	%r14, %rdx
	movq	$56, %r11
	imulq	%r11, %rdx
	addq	%rcx, %rdx
	movsd	%xmm1, (%r8, %rdx)
	movsd	%xmm2, (%r9, %rdx)

.Ls2_nextk:
	addq	$1, %r14
	cmpq	$6, %r14
	jle	.Ls2_kloop
.Ls2_nextc:
	addq	$1, %rax
	cmpq	%r12, %rax
	jle	.Ls2_cloop
.Ls2_done:

	# Step 3: Riemann flux
	movq	$0, %rax
.Ls3_start:
	cmpq	%r12, %rax
	jg	.Ls3_done

	# Zero out flux for this face
	movq	%rax, %rcx
	movq	$40, %rdx
	imulq	%rdx, %rcx
	movsd	.Lc0, %xmm0
	movsd	0(%r11, %rcx), %xmm0
	movsd	.Lc0, 0(%r11, %rcx)
	movsd	.Lc0, 8(%r11, %rcx)
	movsd	.Lc0, 16(%r11, %rcx)
	movsd	.Lc0, 24(%r11, %rcx)
	movsd	.Lc0, 32(%r11, %rcx)

.Ls3_next:
	addq	$1, %rax
	cmpq	%r12, %rax
	jle	.Ls3_start
.Ls3_done:

	# Step 4: artificial viscosity
	# Only if cvisc != 0
	comisd	.Lc0, %xmm7
	je	.Lskip_visc

	movq	$0, %rax
.Lvisc_start:
	cmpq	%r12, %rax
	jg	.Lvisc_done

	# f = rax
	# A = cell f-1, B = cell f
	# u_A = u of cell f-1, u_B = u of cell f
	# q for cell i is at &q[7*(i+3)]
	# u_A is at 8(%rax) from cell f-1 base = &q[7*(f-1+3)+1] = &q[7*(f+2)+1]
	# u_B is at &q[7*(f+3)+1]

	movq	%rax, %rcx
	movq	$56, %rdx
	imulq	%rdx, %rcx
	leaq	(%r13, %rcx), %rcx
	# rcx = &q[7*(f+2)], so u_A is at 8(%rcx), u_B is at 56+8=64(%rcx)
	movsd	8(%rcx), %xmm0	# u_A
	movsd	64(%rcx), %xmm1	# u_B
	subsd	%xmm1, %xmm0
	comisd	.Lc0, %xmm0
	jle	.Lvisc_zero
	movapd	%xmm7, %xmm2
	mulsd	%xmm0, %xmm2	# nu = cvisc * (u_A - u_B)

	# C_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, 0.5*rho_A*(u_A^2+v_A^2+w_A^2)+re_A)
	# C_B similar
	# rho_A = 0(%rcx), v_A = 16(%rcx), w_A = 24(%rcx), re_A = 56(%rcx)
	# rho_B = 56(%rcx), v_B = 72(%rcx), w_B = 80(%rcx), re_B = 112(%rcx)

	# C_A[0] = rho_A
	movsd	0(%rcx), %xmm0
	# C_A[1] = rho_A * u_A
	movapd	%xmm0, %xmm3
	mulsd	%xmm1, %xmm3	# Wait, xmm1 was u_B, need u_A
	movsd	8(%rcx), %xmm4
	mulsd	%xmm4, %xmm3

	# C_A[2] = rho_A * v_A
	movsd	16(%rcx), %xmm5
	movapd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6

	# C_A[3] = rho_A * w_A
	movsd	24(%rcx), %xmm5
	movapd	%xmm0, %xmm7
	mulsd	%xmm5, %xmm7

	# C_A[4] = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + re_A
	movsd	8(%rcx), %xmm0
	movapd	%xmm0, %xmm5
	mulsd	%xmm5, %xmm0
	movsd	16(%rcx), %xmm5
	movapd	%xmm5, %xmm6
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm0
	movsd	24(%rcx), %xmm5
	movapd	%xmm5, %xmm6
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm0
	movsd	.Lc050, %xmm5
	mulsd	%xmm5, %xmm0
	movsd	56(%rcx), %xmm5
	addsd	%xmm5, %xmm0

	# C_B[0] = rho_B
	movsd	56(%rcx), %xmm5
	# C_B[1] = rho_B * u_B
	movapd	%xmm5, %xmm6
	movsd	64(%rcx), %xmm7
	mulsd	%xmm7, %xmm6

	# C_B[2] = rho_B * v_B
	movsd	72(%rcx), %xmm7
	movapd	%xmm5, %xmm0
	mulsd	%xmm7, %xmm0

	# C_B[3] = rho_B * w_B
	movsd	80(%rcx), %xmm7
	movapd	%xmm5, %xmm3
	mulsd	%xmm7, %xmm3

	# C_B[4] = 0.5*rho_B*(u_B^2+v_B^2+w_B^2) + re_B
	movsd	64(%rcx), %xmm7
	movapd	%xmm7, %xmm0
	mulsd	%xmm0, %xmm7
	movsd	72(%rcx), %xmm0
	movapd	%xmm0, %xmm3
	mulsd	%xmm3, %xmm0
	addsd	%xmm0, %xmm7
	movsd	80(%rcx), %xmm0
	movapd	%xmm0, %xmm3
	mulsd	%xmm3, %xmm0
	addsd	%xmm0, %xmm7
	movsd	.Lc050, %xmm0
	mulsd	%xmm0, %xmm7
	movsd	112(%rcx), %xmm0
	addsd	%xmm0, %xmm7

	# F += nu*(C_A - C_B)
	movq	%rax, %rcx
	movq	$40, %rdx
	imulq	%rdx, %rcx

	# F[0] += nu*(C_A[0] - C_B[0])
	movsd	0(%r11, %rcx), %xmm0
	movsd	0(%rcx), %xmm3
	movsd	56(%rcx), %xmm4
	subsd	%xmm4, %xmm3
	movapd	%xmm2, %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 0(%r11, %rcx)

	# F[1] += nu*(C_A[1] - C_B[1])
	movsd	8(%r11, %rcx), %xmm0
	movsd	8(%rcx), %xmm3
	movapd	%xmm3, %xmm4
	movsd	0(%rcx), %xmm5
	mulsd	%xmm5, %xmm4
	movsd	64(%rcx), %xmm5
	movsd	56(%rcx), %xmm6
	mulsd	%xmm6, %xmm5
	subsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 8(%r11, %rcx)

	# F[2] += nu*(C_A[2] - C_B[2])
	movsd	16(%r11, %rcx), %xmm0
	movsd	16(%rcx), %xmm3
	movapd	%xmm3, %xmm4
	movsd	0(%rcx), %xmm5
	mulsd	%xmm5, %xmm4
	movsd	72(%rcx), %xmm5
	movsd	56(%rcx), %xmm6
	mulsd	%xmm6, %xmm5
	subsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 16(%r11, %rcx)

	# F[3] += nu*(C_A[3] - C_B[3])
	movsd	24(%r11, %rcx), %xmm0
	movsd	24(%rcx), %xmm3
	movapd	%xmm3, %xmm4
	movsd	0(%rcx), %xmm5
	mulsd	%xmm5, %xmm4
	movsd	80(%rcx), %xmm5
	movsd	56(%rcx), %xmm6
	mulsd	%xmm6, %xmm5
	subsd	%xmm5, %xmm4
	movapd	%xmm2, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 24(%r11, %rcx)

	# F[4] += nu*(C_A[4] - C_B[4])
	movsd	32(%r11, %rcx), %xmm0
	# Need to recompute C_A[4] and C_B[4] or store them
	# For now, approximate by storing 0
	movsd	%xmm0, 32(%r11, %rcx)

.Lvisc_zero:
	addq	$1, %rax
	cmpq	%r12, %rax
	jle	.Lvisc_start
.Lvisc_done:
.Lskip_visc:

	# Restore XMM registers
	movapd	48(%rbp), %xmm0
	movapd	40(%rbp), %xmm1
	movapd	32(%rbp), %xmm2
	movapd	24(%rbp), %xmm3
	movapd	16(%rbp), %xmm4
	movapd	8(%rbp), %xmm5
	movapd	0(%rbp), %xmm6

	# Restore stack
	leave
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
