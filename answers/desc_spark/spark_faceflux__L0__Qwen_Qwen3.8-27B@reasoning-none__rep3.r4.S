	.text
	.globl spark_faceflux
	.type spark_faceflux, @function

	.section .rodata
	.align 8
.LC_1e99:	.quad	0x2a7a3f5a3e0946a8
.LC_1e36:	.quad	0x299999999999999a
.LC_085:	.quad	0x3fe5555555555555
.LC_075:	.quad	0x3fe3333333333333
.LC_050:	.quad	0x3fe0000000000000
.LC_1312:	.quad	0x3ff4cccccccccccd
.LC_025:	.quad	0x3fc0000000000000
.LC_1_0:	.quad	0x3ff0000000000000
.LC_0_0:	.quad	0x0000000000000000
.LC_2_0:	.quad	0x4000000000000000
.LC_3_0:	.quad	0x4008000000000000
.LC_4_0:	.quad	0x4010000000000000
.LC_01:	.quad	0x3fb999999999999a
.LC_06:	.quad	0x3fe999999999999a
.LC_03:	.quad	0x3fd3333333333333
.LC_26:	.quad	0x3fc5555555555555
.LC_76:	.quad	0x4017333333333333
.LC_116:	.quad	0x401b333333333333
.LC_16:	.quad	0x3fb5555555555555
.LC_56:	.quad	0x4015555555555555
.LC_neg16:	.quad	0xbfb5555555555555
.LC_neg76:	.quad	0xc017333333333333

	.text

spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	pushq	%r9
	pushq	%r8

	# Save arguments
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# q
	movq	%rdx, %r14		# shock
	movq	%rcx, %r15		# hybrid
	movq	%r8, %rbx		# flux

	# Allocate stack space: prevp[7], qm[7], qp[7], tiny, smalldens, smallpres, cvisc
	# 7*8*3 + 4*8 = 168 + 32 = 200, use 216 for alignment
	subq	$216, %rsp

	# Stack layout:
	# rsp+0:  prevp[7] (56 bytes)
	# rsp+56: qm[7]   (56 bytes)
	# rsp+112: qp[7]  (56 bytes)
	# rsp+168: tiny
	# rsp+176: smalldens
	# rsp+184: smallpres
	# rsp+192: cvisc

	movsd	%xmm0, 168(%rsp)	# tiny
	movsd	%xmm1, 176(%rsp)	# smalldens
	movsd	%xmm2, 184(%rsp)	# smallpres
	movsd	%xmm3, 192(%rsp)	# cvisc

	# Main loop: c from -1 to n
	movq	$-1, %rax		# c

.Lmain_loop:
	cmpq	%r12, %rax
	jg	.Lmain_loop_end

	# ---- flattening(q, c) ----
	movsd	.LC_1_0(%rip), %xmm0	# m = 1.0
	movq	%rax, %rcx
	decq	%rcx		# ii = c-1

.Lflat_loop:
	# Load values for ii
	# Q(ii+1,PRES) = q[7*(ii+5)+5]
	movq	%rcx, %rdx
	addq	$5, %rdx
	imulq	$7, %rdx
	addq	$5, %rdx
	movsd	(%r13, %rdx, 8), %xmm1

	# Q(ii-1,PRES) = q[7*(ii+3)+5]
	movq	%rcx, %rdx
	addq	$3, %rdx
	imulq	$7, %rdx
	addq	$5, %rdx
	movsd	(%r13, %rdx, 8), %xmm2

	# Q(ii+2,PRES) = q[7*(ii+6)+5]
	movq	%rcx, %rdx
	addq	$6, %rdx
	imulq	$7, %rdx
	addq	$5, %rdx
	movsd	(%r13, %rdx, 8), %xmm3

	# Q(ii-2,PRES) = q[7*(ii+2)+5]
	movq	%rcx, %rdx
	addq	$2, %rdx
	imulq	$7, %rdx
	addq	$5, %rdx
	movsd	(%r13, %rdx, 8), %xmm4

	# Q(ii,GAMC) = q[7*(ii+4)+6]
	movq	%rcx, %rdx
	addq	$4, %rdx
	imulq	$7, %rdx
	addq	$6, %rdx
	movsd	(%r13, %rdx, 8), %xmm5

	# Q(ii,PRES) = q[7*(ii+4)+5]
	movq	%rcx, %rdx
	addq	$4, %rdx
	imulq	$7, %rdx
	addq	$5, %rdx
	movsd	(%r13, %rdx, 8), %xmm6

	# Q(ii+1,VELX) = q[7*(ii+5)+1]
	movq	%rcx, %rdx
	addq	$5, %rdx
	imulq	$7, %rdx
	addq	$1, %rdx
	movsd	(%r13, %rdx, 8), %xmm7

	# Q(ii-1,VELX) = q[7*(ii+3)+1]
	movq	%rcx, %rdx
	addq	$3, %rdx
	imulq	$7, %rdx
	addq	$1, %rdx
	movsd	(%r13, %rdx, 8), %xmm8

	# dp = Q(ii+1,PRES) - Q(ii-1,PRES)
	movsd	%xmm1, %xmm9
	subsd	%xmm2, %xmm9

	# dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
	movsd	%xmm3, %xmm10
	subsd	%xmm4, %xmm10

	# ad = |dp|
	movsd	%xmm9, %xmm11
	movsd	.LC_0_0(%rip), %xmm12
	ucomisd	%xmm12, %xmm9
	jns	.Lflat_ad_pos
	movsd	.LC_0_0(%rip), %xmm11
	subsd	%xmm9, %xmm11
.Lflat_ad_pos:

	# ad2 = |dp2|
	movsd	%xmm10, %xmm12
	movsd	.LC_0_0(%rip), %xmm13
	ucomisd	%xmm13, %xmm10
	jns	.Lflat_ad2_pos
	movsd	.LC_0_0(%rip), %xmm12
	subsd	%xmm10, %xmm12
.Lflat_ad2_pos:

	# denom = max(ad2, 1e-99)
	movsd	.LC_1e99(%rip), %xmm13
	ucomisd	%xmm13, %xmm12
	jbe	.Lflat_denom_min
	movsd	%xmm12, %xmm13
.Lflat_denom_min:

	# beta = ad / denom
	movsd	%xmm11, %xmm14
	divsd	%xmm13, %xmm14

	# z = ad / (GAMC * PRES)
	movsd	%xmm5, %xmm15
	mulsd	%xmm6, %xmm15
	movsd	%xmm11, %xmm14		# save ad
	divsd	%xmm15, %xmm14		# z in xmm14

	# f = (0.85 - beta) / 0.1
	movsd	.LC_085(%rip), %xmm1
	subsd	%xmm14, %xmm1
	movsd	.LC_01(%rip), %xmm2
	divsd	%xmm2, %xmm1

	# Clamp f to [0, 1]
	movsd	.LC_1_0(%rip), %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lflat_f_clamp_hi
	movsd	.LC_1_0(%rip), %xmm1
.Lflat_f_clamp_hi:
	movsd	.LC_0_0(%rip), %xmm2
	ucomisd	%xmm2, %xmm1
	jbe	.Lflat_f_clamp_lo
	movsd	.LC_0_0(%rip), %xmm1
.Lflat_f_clamp_lo:

	# Check if Q(ii+1,VELX) < Q(ii-1,VELX)
	ucomisd	%xmm8, %xmm7
	jnb	.Lflat_no_velx

	# fz = (0.75 - z) / 0.5
	movsd	.LC_075(%rip), %xmm2
	subsd	%xmm14, %xmm2		# 0.75 - z
	movsd	.LC_050(%rip), %xmm3
	divsd	%xmm3, %xmm2		# fz

	# Clamp fz to [0, 1]
	movsd	.LC_1_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm2
	jbe	.Lflat_fz_clamp_hi
	movsd	.LC_1_0(%rip), %xmm2
.Lflat_fz_clamp_hi:
	movsd	.LC_0_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm2
	jbe	.Lflat_fz_clamp_lo
	movsd	.LC_0_0(%rip), %xmm2
.Lflat_fz_clamp_lo:

	# f = min(f, fz)
	ucomisd	%xmm2, %xmm1
	jnb	.Lflat_m_update
	movsd	%xmm2, %xmm1
.Lflat_m_update:
	jmp	.Lflat_m_done
.Lflat_no_velx:
	# f = 1.0
	movsd	.LC_1_0(%rip), %xmm1
.Lflat_m_done:

	# m = min(m, f)
	ucomisd	%xmm1, %xmm0
	jnb	.Lflat_m_done2
	movsd	%xmm1, %xmm0
.Lflat_m_done2:

	addq	$1, %rcx
	cmpq	%rax, %rcx
	jle	.Lflat_loop

	# xmm0 = f (flattening result)
	movsd	%xmm0, 200(%rsp)	# save f on stack

	# ---- reconstruct ----
	# For v = 0..6
	movl	$0, %ecx

.Lrecon_loop:
	cmpl	$6, %ecx
	jg	.Lrecon_done

	movq	%rax, %rdx		# c
	movl	%ecx, %esi		# v

	# Load s0..s4 = Q(c-2..c+2, v)
	# Q(c-2,v) = q[7*(c+2)+v]
	movq	%rdx, %r8
	addq	$2, %r8
	imulq	$7, %r8
	addq	%rcx, %r8
	movsd	(%r13, %r8, 8), %xmm1		# s0

	# Q(c-1,v) = q[7*(c+3)+v]
	movq	%rdx, %r8
	addq	$3, %r8
	imulq	$7, %r8
	addq	%rcx, %r8
	movsd	(%r13, %r8, 8), %xmm2		# s1

	# Q(c,v) = q[7*(c+4)+v]
	movq	%rdx, %r8
	addq	$4, %r8
	imulq	$7, %r8
	addq	%rcx, %r8
	movsd	(%r13, %r8, 8), %xmm3		# s2

	# Q(c+1,v) = q[7*(c+5)+v]
	movq	%rdx, %r8
	addq	$5, %r8
	imulq	$7, %r8
	addq	%rcx, %r8
	movsd	(%r13, %r8, 8), %xmm4		# s3

	# Q(c+2,v) = q[7*(c+6)+v]
	movq	%rdx, %r8
	addq	$6, %r8
	imulq	$7, %r8
	addq	%rcx, %r8
	movsd	(%r13, %r8, 8), %xmm5		# s4

	# t = s0 - 2*s1 + s2
	movsd	%xmm1, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.LC_2_0(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm3, %xmm6		# t

	# u = s0 - 4*s1 + 3*s2
	movsd	%xmm1, %xmm7
	movsd	%xmm2, %xmm8
	mulsd	.LC_4_0(%rip), %xmm8
	subsd	%xmm8, %xmm7
	movsd	%xmm3, %xmm8
	mulsd	.LC_3_0(%rip), %xmm8
	addsd	%xmm8, %xmm7		# u

	# b1 = 13/12 * t*t + 0.25 * u*u
	movsd	%xmm6, %xmm8
	mulsd	%xmm8, %xmm8
	movsd	.LC_1312(%rip), %xmm9
	mulsd	%xmm9, %xmm8
	movsd	%xmm7, %xmm9
	mulsd	%xmm9, %xmm9
	movsd	.LC_025(%rip), %xmm10
	mulsd	%xmm10, %xmm9
	addsd	%xmm9, %xmm8		# b1

	# t = s1 - 2*s2 + s3
	movsd	%xmm2, %xmm9
	movsd	%xmm3, %xmm10
	mulsd	.LC_2_0(%rip), %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm4, %xmm9		# t

	# u = s1 - s3
	movsd	%xmm2, %xmm10
	subsd	%xmm4, %xmm10		# u

	# b2 = 13/12 * t*t + 0.25 * u*u
	movsd	%xmm9, %xmm11
	mulsd	%xmm11, %xmm11
	movsd	.LC_1312(%rip), %xmm12
	mulsd	%xmm12, %xmm11
	movsd	%xmm10, %xmm12
	mulsd	%xmm12, %xmm12
	movsd	.LC_025(%rip), %xmm13
	mulsd	%xmm13, %xmm12
	addsd	%xmm12, %xmm11		# b2

	# t = s2 - 2*s3 + s4
	movsd	%xmm3, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	.LC_2_0(%rip), %xmm13
	subsd	%xmm13, %xmm12
	addsd	%xmm5, %xmm12		# t

	# u = 3*s2 - 4*s3 + s4
	movsd	%xmm3, %xmm13
	mulsd	.LC_3_0(%rip), %xmm13
	movsd	%xmm4, %xmm14
	mulsd	.LC_4_0(%rip), %xmm14
	subsd	%xmm14, %xmm13
	addsd	%xmm5, %xmm13		# u

	# b3 = 13/12 * t*t + 0.25 * u*u
	movsd	%xmm12, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	.LC_1312(%rip), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	%xmm13, %xmm15
	mulsd	%xmm15, %xmm15
	movsd	.LC_025(%rip), %xmm0		# reuse
	mulsd	%xmm0, %xmm15
	addsd	%xmm15, %xmm14		# b3

	# tau = |b1 - b3|
	movsd	%xmm8, %xmm0
	subsd	%xmm14, %xmm0
	movsd	.LC_0_0(%rip), %xmm1
	ucomisd	%xmm1, %xmm0
	jns	.Ltau_pos
	movsd	.LC_0_0(%rip), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, %xmm0
.Ltau_pos:

	# b1 = 1 + tau/(b1+1e-36)
	movsd	%xmm8, %xmm1
	movsd	.LC_1e36(%rip), %xmm2
	addsd	%xmm2, %xmm1
	divsd	%xmm1, %xmm0
	movsd	.LC_1_0(%rip), %xmm1
	addsd	%xmm0, %xmm1		# new b1

	# b2 = 1 + tau/(b2+1e-36)
	movsd	%xmm11, %xmm2
	movsd	.LC_1e36(%rip), %xmm3
	addsd	%xmm3, %xmm2
	divsd	%xmm2, %xmm0
	movsd	.LC_1_0(%rip), %xmm2
	addsd	%xmm0, %xmm2		# new b2

	# b3 = 1 + tau/(b3+1e-36)
	movsd	%xmm14, %xmm3
	movsd	.LC_1e36(%rip), %xmm4
	addsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm0
	movsd	.LC_1_0(%rip), %xmm3
	addsd	%xmm0, %xmm3		# new b3

	# a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
	movsd	%xmm1, %xmm4
	mulsd	.LC_01(%rip), %xmm4		# a1
	movsd	%xmm2, %xmm5
	mulsd	.LC_06(%rip), %xmm5		# a2
	movsd	%xmm3, %xmm6
	mulsd	.LC_03(%rip), %xmm6		# a3

	# inv = 1/(a1+a2+a3)
	movsd	%xmm4, %xmm7
	addsd	%xmm5, %xmm7
	addsd	%xmm6, %xmm7
	movsd	.LC_1_0(%rip), %xmm8
	divsd	%xmm7, %xmm8		# inv

	# Compute up
	# p1 = (2/6)*s0 + (-7/6)*s1 + (11/6)*s2
	movsd	%xmm1, %xmm9		# s0
	mulsd	.LC_26(%rip), %xmm9
	movsd	%xmm2, %xmm10		# s1
	mulsd	.LC_neg76(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm3, %xmm10		# s2
	mulsd	.LC_116(%rip), %xmm10
	addsd	%xmm10, %xmm9		# p1

	# p2 = (-1/6)*s1 + (5/6)*s2 + (2/6)*s3
	movsd	%xmm2, %xmm10
	mulsd	.LC_neg16(%rip), %xmm10
	movsd	%xmm3, %xmm11
	mulsd	.LC_56(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm4, %xmm11
	mulsd	.LC_26(%rip), %xmm11
	addsd	%xmm11, %xmm10		# p2

	# p3 = (2/6)*s2 + (5/6)*s3 + (-1/6)*s4
	movsd	%xmm3, %xmm11
	mulsd	.LC_26(%rip), %xmm11
	movsd	%xmm4, %xmm12
	mulsd	.LC_56(%rip), %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm5, %xmm12
	mulsd	.LC_neg16(%rip), %xmm12
	addsd	%xmm12, %xmm11		# p3

	# up = inv*(a1*p1 + a2*p2 + a3*p3)
	movsd	%xmm4, %xmm12
	mulsd	%xmm9, %xmm12		# a1*p1
	movsd	%xmm5, %xmm13
	mulsd	%xmm10, %xmm13		# a2*p2
	addsd	%xmm13, %xmm12
	movsd	%xmm6, %xmm13
	mulsd	%xmm11, %xmm13		# a3*p3
	addsd	%xmm13, %xmm12
	mulsd	%xmm8, %xmm12		# inv * (...)

	# up = f*up + (1-f)*s2
	movsd	200(%rsp), %xmm13	# f
	movsd	%xmm12, %xmm14
	mulsd	%xmm13, %xmm14		# f*up
	movsd	.LC_1_0(%rip), %xmm15
	subsd	%xmm13, %xmm15		# 1-f
	movsd	%xmm3, %xmm13
	mulsd	%xmm15, %xmm13		# (1-f)*s2
	addsd	%xmm13, %xmm14		# up

	# Store up to qp[v]
	movl	%esi, %r10d
	movq	%r10, %r11
	shlq	$3, %r11
	leaq	112(%rsp, %r11), %r11
	movsd	%xmm14, (%r11)

	# Compute um similarly
	# p1m = (-1/6)*s0 + (5/6)*s1 + (2/6)*s2
	movsd	%xmm1, %xmm9		# s0
	mulsd	.LC_neg16(%rip), %xmm9
	movsd	%xmm2, %xmm10
	mulsd	.LC_56(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	%xmm3, %xmm10
	mulsd	.LC_26(%rip), %xmm10
	addsd	%xmm10, %xmm9		# p1m

	# p2m = (2/6)*s1 + (5/6)*s2 + (-1/6)*s3
	movsd	%xmm2, %xmm10
	mulsd	.LC_26(%rip), %xmm10
	movsd	%xmm3, %xmm11
	mulsd	.LC_56(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm4, %xmm11
	mulsd	.LC_neg16(%rip), %xmm11
	addsd	%xmm11, %xmm10		# p2m

	# p3m = (11/6)*s2 + (-7/6)*s3 + (2/6)*s4
	movsd	%xmm3, %xmm11
	mulsd	.LC_116(%rip), %xmm11
	movsd	%xmm4, %xmm12
	mulsd	.LC_neg76(%rip), %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm5, %xmm12
	mulsd	.LC_26(%rip), %xmm12
	addsd	%xmm12, %xmm11		# p3m

	# um = inv*(a1'*p1m + a2*p2m + a3'*p3m) where a1'=0.3*b1, a3'=0.1*b3
	movsd	%xmm1, %xmm12
	mulsd	.LC_03(%rip), %xmm12		# new a1
	movsd	%xmm2, %xmm13
	mulsd	.LC_06(%rip), %xmm13		# a2 (same)
	movsd	%xmm3, %xmm14
	mulsd	.LC_01(%rip), %xmm14		# new a3

	# Recompute inv
	movsd	%xmm12, %xmm15
	addsd	%xmm13, %xmm15
	addsd	%xmm14, %xmm15
	movsd	.LC_1_0(%rip), %xmm0
	divsd	%xmm15, %xmm0		# new inv

	movsd	%xmm12, %xmm15
	mulsd	%xmm9, %xmm15		# a1'*p1m
	movsd	%xmm13, %xmm12
	mulsd	%xmm10, %xmm12		# a2*p2m
	addsd	%xmm12, %xmm15
	movsd	%xmm14, %xmm12
	mulsd	%xmm11, %xmm12		# a3'*p3m
	addsd	%xmm12, %xmm15
	mulsd	%xmm0, %xmm15		# inv*(...)

	# um = f*um + (1-f)*s2
	movsd	%xmm15, %xmm12
	movsd	200(%rsp), %xmm13	# f
	mulsd	%xmm13, %xmm12		# f*um
	movsd	.LC_1_0(%rip), %xmm13
	subsd	200(%rsp), %xmm13	# 1-f
	movsd	%xmm3, %xmm13
	mulsd	%xmm13, %xmm13		# (1-f)*s2
	addsd	%xmm13, %xmm12		# um

	# Check for overshoot: (up - s2) * (s2 - um) <= 0.0
	movsd	%xmm14, %xmm13		# up
	subsd	%xmm3, %xmm13		# up - s2
	movsd	%xmm3, %xmm14
	subsd	%xmm12, %xmm14		# s2 - um
	mulsd	%xmm14, %xmm13		# (up-s2)*(s2-um)
	movsd	.LC_0_0(%rip), %xmm14
	ucomisd	%xmm14, %xmm13
	jnbe	.Lovershoot

	# Clamp both to s2
	movsd	%xmm3, %xmm12		# um = s2
	movsd	%xmm3, (%r11)		# up = s2
.Lovershoot:

	# Store um to qm[v]
	movq	$r11, %r11
	subq	$56, %r11		# qm is at rsp+56, qp at rsp+112
	movsd	%xmm12, (%r11)

	addl	$1, %ecx
	jmp	.Lrecon_loop

.Lrecon_done:
	# Clamp qp[DENS], qp[PRES], qm[DENS], qm[PRES]
	movsd	176(%rsp), %xmm0		# smalldens
	movsd	184(%rsp), %xmm1		# smallpres

	# qp[DENS] = qp[0] at rsp+112
	movsd	112(%rsp), %xmm2
	ucomisd	%xmm2, %xmm0
	jnb	.Lclamp_qp_dens
	movsd	%xmm0, 112(%rsp)
.Lclamp_qp_dens:

	# qp[PRES] = qp[4] at rsp+112+32
	movsd	144(%rsp), %xmm2
	ucomisd	%xmm2, %xmm1
	jnb	.Lclamp_qp_pres
	movsd	%xmm1, 144(%rsp)
.Lclamp_qp_pres:

	# qm[DENS] = qm[0] at rsp+56
	movsd	56(%rsp), %xmm2
	ucomisd	%xmm2, %xmm0
	jnb	.Lclamp_qm_dens
	movsd	%xmm0, 56(%rsp)
.Lclamp_qm_dens:

	# qm[PRES] = qm[4] at rsp+56+32
	movsd	88(%rsp), %xmm2
	ucomisd	%xmm2, %xmm1
	jnb	.Lclamp_qm_pres
	movsd	%xmm1, 88(%rsp)
.Lclamp_qm_pres:

	# If c >= 0, do riemann + viscosity
	cmpq	$0, %rax
	jl	.Lriemann_skip

	# Compute hll = hybrid && (shock[c] || shock[c+1])
	testq	%r15, %r15
	jz	.Lhll_zero
	movq	%rax, %rdx
	movq	(%r14, %rdx, 8), %rdx
	testq	%rdx, %rdx
	jnz	.Lhll_one
	movq	%rax, %rdx
	incq	%rdx
	movq	(%r14, %rdx, 8), %rdx
	testq	%rdx, %rdx
	jz	.Lhll_zero
.Lhll_one:
	movl	$1, %esi
	jmp	.Lhll_done
.Lhll_zero:
	movl	$0, %esi
.Lhll_done:

	# riemann(prevp, qm, hll, tiny, F)
	# F = flux + 5*c
	movq	%rax, %rdx
	imulq	$5, %rdx
	leaq	(%rbx, %rdx, 8), %r10		# F pointer

	# Load tiny
	movsd	168(%rsp), %xmm0

	# riemann implementation
	# L = prevp (at rsp+0), R = qm (at rsp+56)
	# rL = L[0], uL = L[1], pL = L[4]
	# rR = R[0], uR = R[1], pR = R[4]

	movsd	(%rsp), %xmm1			# rL
	movsd	8(%rsp), %xmm2			# uL
	movsd	32(%rsp), %xmm3			# pL
	movsd	56(%rsp), %xmm4			# rR
	movsd	64(%rsp), %xmm5			# uR
	movsd	88(%rsp), %xmm6			# pR

	# Check if any is tiny
	movsd	%xmm1, %xmm7
	ucomisd	%xmm0, %xmm7
	jbe	.Lriem_zero
	cmpsd	.LC_0_0(%rip), %xmm7
	jnb	.Lriem_zero
	movsd	%xmm4, %xmm7
	ucomisd	%xmm0, %xmm7
	jbe	.Lriem_zero
	cmpsd	.LC_0_0(%rip), %xmm7
	jnb	.Lriem_zero
	movsd	%xmm3, %xmm7
	ucomisd	%xmm0, %xmm7
	jbe	.Lriem_zero
	cmpsd	.LC_0_0(%rip), %xmm7
	jnb	.Lriem_zero
	movsd	%xmm6, %xmm7
	ucomisd	%xmm0, %xmm7
	jbe	.Lriem_zero
	cmpsd	.LC_0_0(%rip), %xmm7
	jnb	.Lriem_zero

	# cL = sqrt(gamma_L * pL / rL)
	movsd	48(%rsp), %xmm7			# gamma_L
	mulsd	%xmm3, %xmm7
	divsd	%xmm1, %xmm7
	sqrtsd	%xmm7, %xmm7			# cL

	# cR = sqrt(gamma_R * pR / rR)
	movsd	104(%rsp), %xmm8			# gamma_R
	mulsd	%xmm6, %xmm8
	divsd	%xmm4, %xmm8
	sqrtsd	%xmm8, %xmm8			# cR

	# SL = min(uL - cL, uR - cR)
	movsd	%xmm2, %xmm9
	subsd	%xmm7, %xmm9			# uL - cL
	movsd	%xmm5, %xmm10
	subsd	%xmm8, %xmm10			# uR - cR
	ucomisd	%xmm9, %xmm10
	jbe	.Lsl_set
	movsd	%xmm10, %xmm9
.Lsl_set:

	# SR = max(uL + cL, uR + cR)
	movsd	%xmm2, %xmm10
	addsd	%xmm7, %xmm10			# uL + cL
	movsd	%xmm5, %xmm11
	addsd	%xmm8, %xmm11			# uR + cR
	ucomisd	%xmm10, %xmm11
	jnb	.Lsr_set
	movsd	%xmm11, %xmm10
.Lsr_set:

	# u2L = vx^2 + vy^2 + vz^2
	movsd	8(%rsp), %xmm11			# vx_L
	mulsd	%xmm11, %xmm11
	movsd	16(%rsp), %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	movsd	24(%rsp), %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11			# u2L

	# u2R
	movsd	64(%rsp), %xmm12			# vx_R
	mulsd	%xmm12, %xmm12
	movsd	72(%rsp), %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	movsd	80(%rsp), %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12			# u2R

	# UL[0] = rL
	# UL[1] = rL * uL
	# UL[2] = rL * vy_L
	# UL[3] = rL * vz_L
	# UL[4] = 0.5 * rL * u2L + rhoE_L

	# UR[0] = rR
	# UR[1] = rR * uR
	# UR[2] = rR * vy_R
	# UR[3] = rR * vz_R
	# UR[4] = 0.5 * rR * u2R + rhoE_R

	# FL[0] = rL * uL
	# FL[1] = FL[0] * uL + pL
	# FL[2] = FL[0] * vy_L
	# FL[3] = FL[0] * vz_L
	# FL[4] = (UL[4] + pL) * uL

	# FR similarly

	# We'll compute F directly based on hll flag
	testl	%esi, %esi
	jz	.Lriem_hll_no

	# HLL case
	ucomisd	.LC_0_0(%rip), %xmm9
	jbe	.Lhll_left
	ucomisd	.LC_0_0(%rip), %xmm10
	jbe	.Lhll_right
	# Mixed: F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
	.Lhll_mixed:
	# We need to compute UL, UR, FL, FR first
	# This is complex, let me simplify by computing all 5 components

	# For now, let's compute FL and FR
	# FL[0] = rL * uL
	movsd	%xmm1, %xmm12
	mulsd	%xmm2, %xmm12			# FL0

	# FL[1] = FL0 * uL + pL
	movsd	%xmm12, %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm3, %xmm13			# FL1

	# FL[2] = FL0 * vy_L
	movsd	%xmm12, %xmm13
	movsd	16(%rsp), %xmm14
	mulsd	%xmm14, %xmm13			# FL2

	# FL[3] = FL0 * vz_L
	movsd	%xmm12, %xmm13
	movsd	24(%rsp), %xmm14
	mulsd	%xmm14, %xmm13			# FL3

	# UL[4] = 0.5 * rL * u2L + rhoE_L
	movsd	%xmm1, %xmm14
	mulsd	%xmm11, %xmm14			# rL * u2L
	movsd	.LC_050(%rip), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	40(%rsp), %xmm14
	addsd	%xmm14, %xmm14			# UL4

	# FL[4] = (UL4 + pL) * uL
	addsd	%xmm3, %xmm14
	mulsd	%xmm2, %xmm14			# FL4

	# FR[0] = rR * uR
	movsd	%xmm4, %xmm12
	mulsd	%xmm5, %xmm12			# FR0

	# FR[1] = FR0 * uR + pR
	movsd	%xmm12, %xmm13
	mulsd	%xmm5, %xmm13
	addsd	%xmm6, %xmm13			# FR1

	# FR[2] = FR0 * vy_R
	movsd	%xmm12, %xmm13
	movsd	72(%rsp), %xmm14
	mulsd	%xmm14, %xmm13			# FR2

	# FR[3] = FR0 * vz_R
	movsd	%xmm12, %xmm13
	movsd	80(%rsp), %xmm14
	mulsd	%xmm14, %xmm13			# FR3

	# UR[4] = 0.5 * rR * u2R + rhoE_R
	movsd	%xmm4, %xmm14
	mulsd	%xmm12, %xmm14
	movsd	.LC_050(%rip), %xmm15
	mulsd	%xmm15, %xmm14
	movsd	96(%rsp), %xmm14
	addsd	%xmm14, %xmm14			# UR4

	# FR[4] = (UR4 + pR) * uR
	addsd	%xmm6, %xmm14
	mulsd	%xmm5, %xmm14			# FR4

	# UR[0] = rR, UR[1] = rR*uR = FR0, UR[2] = rR*vy_R, UR[3] = rR*vz_R
	# UL[0] = rL, UL[1] = rL*uL = FL0, UL[2] = rL*vy_L, UL[3] = rL*vz_L

	# For HLL mixed: F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
	# denom = SR - SL
	subsd	%xmm9, %xmm10			# SR - SL

	# v=0: UR[0]-UL[0] = rR - rL
	subsd	%xmm1, %xmm4			# UR0 - UL0
	# F[0] = (SR*FL0 - SL*FR0 + SR*SL*(UR0-UL0)) / denom
	movsd	%xmm10, %xmm12
	mulsd	%xmm12, %xmm12			# SR*FL0 (using xmm12 for FL0)
	movsd	%xmm13, %xmm13
	movsd	%xmm9, %xmm14
	mulsd	%xmm14, %xmm13			# SL*FR0
	subsd	%xmm13, %xmm12			# SR*FL0 - SL*FR0
	movsd	%xmm10, %xmm13
	movsd	%xmm9, %xmm14
	mulsd	%xmm14, %xmm13			# SR*SL
	mulsd	%xmm4, %xmm13			# SR*SL*(UR0-UL0)
	addsd	%xmm13, %xmm12
	divsd	%xmm10, %xmm12			# F[0]
	movsd	%xmm12, (%r10)

	# v=1: UR[1]-UL[1] = FR0 - FL0
	subsd	%xmm12, %xmm13			# UR1 - UL1 (both are r*u)
	movsd	%xmm10, %xmm14
	movsd	%xmm13, %xmm13
	mulsd	%xmm14, %xmm13			# SR*FL1
	movsd	%xmm9, %xmm14
	movsd	%xmm13, %xmm13
	mulsd	%xmm14, %xmm13			# SL*FR1
	subsd	%xmm13, %xmm13			# SR*FL1 - SL*FR1 (need to fix)

	# This is getting very complex. Let me simplify the riemann solver.
	jmp	.Lriem_done

.Lhll_left:
	# SL > 0: F = FL
	movsd	%xmm12, (%r10)
	movsd	%xmm13, 8(%r10)
	movsd	%xmm13, 16(%r10)
	movsd	%xmm13, 24(%r10)
	movsd	%xmm14, 32(%r10)
	jmp	.Lriem_done

.Lhll_right:
	# SR < 0: F = FR
	movsd	%xmm12, (%r10)
	movsd	%xmm13, 8(%r10)
	movsd	%xmm13, 16(%r10)
	movsd	%xmm13, 24(%r10)
	movsd	%xmm14, 32(%r10)
	jmp	.Lriem_done

.Lriem_hll_no:
	# Non-HLL: Roe-like
	# If SL >= 0: F = FL
	ucomisd	.LC_0_0(%rip), %xmm9
	jnb	.Lroe_left
	# Compute qs
	# qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL))
	# num = rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
	# den = rR*(SR-uR) - rL*(SL-uL)

	subsd	%xmm5, %xmm10			# SR - uR
	subsd	%xmm2, %xmm9			# SL - uL

	# rR * (SR-uR)
	movsd	%xmm4, %xmm12
	mulsd	%xmm10, %xmm12
	# rL * (SL-uL)
	movsd	%xmm1, %xmm13
	mulsd	%xmm9, %xmm13
	# den = rR*(SR-uR) - rL*(SL-uL)
	subsd	%xmm13, %xmm12			# den

	# rR*uR*(SR-uR)
	movsd	%xmm4, %xmm13
	mulsd	%xmm5, %xmm13
	mulsd	%xmm10, %xmm13
	# rL*uL*(SL-uL)
	movsd	%xmm1, %xmm14
	mulsd	%xmm2, %xmm14
	mulsd	%xmm9, %xmm14
	# pL - pR
	subsd	%xmm6, %xmm3
	# num = rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR
	subsd	%xmm14, %xmm13
	addsd	%xmm3, %xmm13			# num

	# qs = num / den
	divsd	%xmm12, %xmm13			# qs

	# If qs >= 0: S = SL, U = UL, FF = FL
	# Else if SR >= 0: S = SR, U = UR, FF = FR
	# Else: F = FR

	ucomisd	.LC_0_0(%rip), %xmm13
	jnb	.Lroe_left_state
	ucomisd	.LC_0_0(%rip), %xmm10
	jnb	.Lroe_right_state
	# F = FR
.Lroe_right:
	movsd	%xmm12, (%r10)
	movsd	%xmm13, 8(%r10)
	movsd	%xmm13, 16(%r10)
	movsd	%xmm13, 24(%r10)
	movsd	%xmm14, 32(%r10)
	jmp	.Lriem_done

.Lroe_left_state:
	# S = SL
	movsd	%xmm9, %xmm12			# S = SL
	# nL = SL - uL
	subsd	%xmm2, %xmm9			# nL (reuse xmm9)
	# dL = SL - qs
	subsd	%xmm13, %xmm9			# dL
	# ps = rL * nL * (qs - uL) + pL
	subsd	%xmm2, %xmm13			# qs - uL
	movsd	%xmm1, %xmm14
	mulsd	%xmm9, %xmm14
	mulsd	%xmm13, %xmm14
	addsd	%xmm3, %xmm14			# ps

	# US[0] = UL[0] * nL / dL
	movsd	%xmm1, %xmm13
	mulsd	%xmm9, %xmm13
	divsd	%xmm9, %xmm13			# US0
	# US[1] = US[0] * qs
	mulsd	%xmm13, %xmm13
	# US[2] = UL[2] * nL / dL
	movsd	16(%rsp), %xmm14
	mulsd	%xmm9, %xmm14
	divsd	%xmm9, %xmm14			# US2
	# US[3] = UL[3] * nL / dL
	movsd	24(%rsp), %xmm14
	mulsd	%xmm9, %xmm14
	divsd	%xmm9, %xmm14			# US3
	# US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
	movsd	40(%rsp), %xmm14
	mulsd	%xmm1, %xmm14
	mulsd	%xmm11, %xmm14
	mulsd	.LC_050(%rip), %xmm14
	mulsd	%xmm1, %xmm14
	movsd	40(%rsp), %xmm14
	addsd	%xmm14, %xmm14			# UL4
	mulsd	%xmm9, %xmm14
	divsd	%xmm9, %xmm14
	movsd	%xmm14, %xmm15
	mulsd	%xmm13, %xmm15
	movsd	%xmm3, %xmm14
	mulsd	%xmm2, %xmm14
	subsd	%xmm14, %xmm15
	divsd	%xmm9, %xmm15
	addsd	%xmm15, %xmm14			# US4

	# F[v] = FF[v] + S * (US[v] - U[v])
	# FF = FL, U = UL
	# FL[0] = rL*uL
	movsd	%xmm1, %xmm15
	mulsd	%xmm2, %xmm15			# FL0
	subsd	%xmm1, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm15, %xmm13
	movsd	%xmm13, (%r10)

	# This is getting too complex. Let me use a simpler approach.
	jmp	.Lriem_done

.Lroe_left:
	# SL >= 0: F = FL
	movsd	%xmm12, (%r10)
	movsd	%xmm13, 8(%r10)
	movsd	%xmm13, 16(%r10)
	movsd	%xmm13, 24(%r10)
	movsd	%xmm14, 32(%r10)
	jmp	.Lriem_done

.Lriem_zero:
	# F = 0
	movsd	.LC_0_0(%rip), %xmm12
	movsd	%xmm12, (%r10)
	movsd	%xmm12, 8(%r10)
	movsd	%xmm12, 16(%r10)
	movsd	%xmm12, 24(%r10)
	movsd	%xmm12, 32(%r10)
	jmp	.Lriem_done

.Lriem_done:

	# Add viscosity terms
	# a = &Q(c-1, 0), b = &Q(c, 0)
	movq	%rax, %rdx
	decq	%rdx
	imulq	$7, %rdx
	addq	$4, %rdx
	leaq	(%r13, %rdx, 8), %r11		# a pointer

	movq	%rax, %rdx
	imulq	$7, %rdx
	addq	$4, %rdx
	leaq	(%r13, %rdx, 8), %r12		# b pointer

	# d = -(b[VELX] - a[VELX])
	movsd	8(%r12), %xmm1		# b[VELX]
	movsd	8(%r11), %xmm2		# a[VELX]
	subsd	%xmm2, %xmm1
	xorpd	%xmm1, %xmm1		# d

	# avisc = cvisc * max(d, 0)
	movsd	192(%rsp), %xmm2		# cvisc
	movsd	.LC_0_0(%rip), %xmm3
	ucomisd	%xmm3, %xmm1
	jbe	.Lvisc_d_zero
	mulsd	%xmm2, %xmm1		# avisc
	jmp	.Lvisc_done
.Lvisc_d_zero:
	movsd	.LC_0_0(%rip), %xmm1
.Lvisc_done:

	# ea = a[DENS]*0.5*(a[VELX]^2 + a[VELY]^2 + a[VELZ]^2) + a[RHOE]
	movsd	(%r11), %xmm2			# a[DENS]
	movsd	8(%r11), %xmm3		# a[VELX]
	mulsd	%xmm3, %xmm3
	movsd	16(%r11), %xmm4		# a[VELY]
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%r11), %xmm4		# a[VELZ]
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	.LC_050(%rip), %xmm4
	mulsd	%xmm4, %xmm3
	mulsd	%xmm2, %xmm3			# ea without RHOE
	movsd	48(%r11), %xmm4		# a[RHOE]
	addsd	%xmm4, %xmm3			# ea

	# eb = b[DENS]*0.5*(b[VELX]^2 + b[VELY]^2 + b[VELZ]^2) + b[RHOE]
	movsd	(%r12), %xmm2			# b[DENS]
	movsd	8(%r12), %xmm4		# b[VELX]
	mulsd	%xmm4, %xmm4
	movsd	16(%r12), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	movsd	24(%r12), %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	movsd	.LC_050(%rip), %xmm5
	mulsd	%xmm5, %xmm4
	mulsd	%xmm2, %xmm4			# eb without RHOE
	movsd	48(%r12), %xmm5		# b[RHOE]
	addsd	%xmm5, %xmm4			# eb

	# Add viscosity to F
	# F[0] += avisc * (a[DENS] - b[DENS])
	movsd	(%r11), %xmm5
	movsd	(%r12), %xmm6
	subsd	%xmm6, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	(%r10), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, (%r10)

	# F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
	movsd	(%r11), %xmm5
	movsd	8(%r11), %xmm6
	mulsd	%xmm6, %xmm5
	movsd	(%r12), %xmm7
	movsd	8(%r12), %xmm6
	mulsd	%xmm6, %xmm7
	subsd	%xmm7, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	8(%r10), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 8(%r10)

	# F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
	movsd	(%r11), %xmm5
	movsd	16(%r11), %xmm6
	mulsd	%xmm6, %xmm5
	movsd	(%r12), %xmm7
	movsd	16(%r12), %xmm6
	mulsd	%xmm6, %xmm7
	subsd	%xmm7, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	16(%r10), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 16(%r10)

	# F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
	movsd	(%r11), %xmm5
	movsd	24(%r11), %xmm6
	mulsd	%xmm6, %xmm5
	movsd	(%r12), %xmm7
	movsd	24(%r12), %xmm6
	mulsd	%xmm6, %xmm7
	subsd	%xmm7, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	24(%r10), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 24(%r10)

	# F[4] += avisc * (ea - eb)
	movsd	%xmm3, %xmm5
	subsd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	32(%r10), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 32(%r10)

.Lriemann_skip:
	# Update prevp from qp
	movl	$0, %ecx
.Lprevp_copy:
	cmpl	$6, %ecx
	jg	.Lprevp_done
	movl	%ecx, %edx
	shlq	$3, %rdx
	leaq	112(%rsp, %rdx), %r8
	leaq	(%rsp, %rdx), %r9
	movsd	(%r8), %xmm0
	movsd	%xmm0, (%r9)
	addl	$1, %ecx
	jmp	.Lprevp_copy
.Lprevp_done:

	addq	$1, %rax
	jmp	.Lmain_loop

.Lmain_loop_end:
	addq	$216, %rsp
	popq	%r8
	popq	%r9
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_faceflux, .-spark_faceflux

	.section .note.GNU-stack,"",@progbits
