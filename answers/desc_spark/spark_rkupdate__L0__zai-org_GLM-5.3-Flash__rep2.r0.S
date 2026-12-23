	.section .rodata
	.align 16
.LChalf:
	.double	0.5
.LCone:
	.double	1.0

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
	.p2align 4
spark_rkupdate:
	vdivsd	%xmm1, %xmm0, %xmm8		# r = dt/dx
	vbroadcastsd %xmm2, %ymm0		# c1 x4
	vbroadcastsd %xmm3, %ymm1		# c2 x4
	vbroadcastsd %xmm4, %ymm7		# c3 x4
	vbroadcastsd %xmm5, %ymm3		# smalldens x4
	vbroadcastsd %xmm8, %ymm2		# r x4
	vmovsd	8(%rsp), %xmm8			# smalle (stack arg)
	vbroadcastsd %xmm8, %ymm4		# smalle x4
	vmovddup .LCone(%rip), %ymm5		# 1.0 x4
	vxorpd	%ymm6, %ymm6, %ymm6		# zeros x4
	movq	%rcx, %r10			# flux pointer

	.p2align 4
.Lloop:
	vmovupd	(%r10), %ymm10			# fl[0..3]
	vmovupd	40(%r10), %ymm11		# fr[0..3]
	vmovsd	32(%r10), %xmm14		# fl[4]
	vmovsd	72(%r10), %xmm15		# fr[4]

	vsubpd	%ymm10, %ymm11, %ymm11		# fr - fl
	vmulpd	%ymm2, %ymm11, %ymm11		# r*(fr-fl)
	vsubpd	%ymm11, %ymm6, %ymm11		# -(r*(fr-fl))
	vmulpd	%ymm7, %ymm11, %ymm11		# flux vector term

	vsubsd	%xmm14, %xmm15, %xmm14		# fr4 - fl4
	vmulsd	%xmm2, %xmm14, %xmm14		# r*(fr4-fl4)
	vsubsd	%xmm14, %xmm6, %xmm14		# negate
	vmulsd	%xmm7, %xmm14, %xmm14		# term4 (scalar)

	vmovupd	(%rsi), %ymm8			# a[0..3]
	vmovsd	32(%rsi), %xmm12		# a[4]
	vmovupd	(%rdx), %ymm9			# b[0..3]
	vmovsd	32(%rdx), %xmm13		# b[4]

	vmulsd	%xmm12, %xmm8, %xmm12		# u0e = a0*a4
	vmulsd	%xmm13, %xmm9, %xmm13		# use = b0*b4

	vmulsd	%xmm0, %xmm12, %xmm12		# *c1
	vmulsd	%xmm1, %xmm13, %xmm13		# *c2
	vaddsd	%xmm13, %xmm12, %xmm12
	vaddsd	%xmm14, %xmm12, %xmm12		# u4

	vbroadcastsd %xmm8, %ymm15		# a0 x4
	vblendpd $0x01, %ymm5, %ymm8, %ymm8	# [1,a1,a2,a3]
	vmulpd	%ymm15, %ymm8, %ymm8		# u0[0..3]

	vbroadcastsd %xmm9, %ymm15		# b0 x4
	vblendpd $0x01, %ymm5, %ymm9, %ymm9	# [1,b1,b2,b3]
	vmulpd	%ymm15, %ymm9, %ymm9		# us[0..3]

	vmulpd	%ymm0, %ymm8, %ymm8		# c1*u0
	vmulpd	%ymm1, %ymm9, %ymm9		# c2*us
	vaddpd	%ymm9, %ymm8, %ymm9		# c1*u0 + c2*us
	vaddpd	%ymm11, %ymm9, %ymm8		# u[0..3]

	vmaxsd	%xmm3, %xmm8, %xmm10		# rho = max(u0, smalldens)
	vbroadcastsd %xmm10, %ymm9		# rho x4
	vdivpd	%ymm9, %ymm8, %ymm8		# [1, vx, vy, vz]
	vdivsd	%xmm10, %xmm12, %xmm13		# e = u4/rho
	vmaxsd	%xmm4, %xmm13, %xmm13		# e = max(e, smalle)

	vblendpd $0x0E, %ymm8, %ymm9, %ymm9	# [rho, vx, vy, vz]
	vmovupd	%ymm9, (%rdx)

	vblendpd $0x01, %ymm6, %ymm8, %ymm15	# [0, vx, vy, vz]
	vmulpd	%ymm15, %ymm15, %ymm15		# squares
	vextractf128 $0x01, %ymm15, %xmm8	# [vy^2, vz^2]
	vshufpd	$0x01, %xmm15, %xmm15, %xmm9	# [vx^2, ...]
	vaddsd	%xmm9, %xmm8, %xmm8		# vx^2 + vy^2
	vunpckhpd %xmm8, %xmm8, %xmm9		# [vz^2, vz^2]
	vaddsd	%xmm9, %xmm8, %xmm8		# vx^2 + vy^2 + vz^2
	vmulsd	.LChalf(%rip), %xmm8, %xmm8	# * 0.5
	vsubsd	%xmm8, %xmm13, %xmm8		# ei = e - 0.5*sum
	vmaxsd	%xmm4, %xmm8, %xmm8		# ei = max(ei, smalle)

	vmovsd	%xmm8, 40(%rdx)			# b[EINT]
	vmovsd	%xmm13, 32(%rdx)		# b[ENER]

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %r10
	decq	%rdi
	jne	.Lloop

	ret
.Lfnend:
	.size	spark_rkupdate, .Lfnend - spark_rkupdate
