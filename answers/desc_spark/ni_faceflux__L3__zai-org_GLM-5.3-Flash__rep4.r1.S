# ni_faceflux -- WENO reconstruction + Riemann solver + viscosity for NI/Castro-style
# hydro fluxes.  GNU assembler, AT&T syntax, x86-64 System V, SSE2/AVX/AVX2 only.
	.section .rodata
	.align 32
.Lv1312:
	.rept 8
	.double 1.0833333333333333	# 13/12
	.endr
	.align 32
.Lv025:
	.rept 8
	.double 0.25
	.endr
	.align 32
.Lv3:
	.rept 8
	.double 3.0
	.endr
	.align 32
.Lv5:
	.rept 8
	.double 5.0
	.endr
	.align 32
.Lv7:
	.rept 8
	.double 7.0
	.endr
	.align 32
.Lv11:
	.rept 8
	.double 11.0
	.endr
	.align 32
.Lvsix:
	.rept 8
	.double 6.0
	.endr
	.align 32
.Lvone:
	.rept 8
	.double 1.0
	.endr
	.align 32
.Lveps36:
	.rept 8
	.double 1e-36
	.endr
	.align 32
.Lvzero:
	.rept 8
	.double 0.0
	.endr
	.align 32
.Lvabs:
	.rept 8
	.quad 0x7fffffffffffffff
	.endr
	.align 32
.Lvw01:
	.rept 8
	.double 0.1
	.endr
	.align 32
.Lvw06:
	.rept 8
	.double 0.6
	.endr
	.align 32
.Lvw03:
	.rept 8
	.double 0.3
	.endr
	.align 8
.Labs:
	.quad 0x7fffffffffffffff
	.align 8
.Leps99:
	.double 1e-99
	.align 8
.Lc085:
	.double 0.85
	.align 8
.Lc010:
	.double 0.1
	.align 8
.Lc075:
	.double 0.75
	.align 8
.Lchalf:
	.double 0.5
	.align 8
.Lone:
	.double 1.0

	.text
	.p2align 4
	.globl ni_faceflux
	.type ni_faceflux, @function
ni_faceflux:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $448, %rsp
	# r12 = n, r13 = q, r14 = flux, r15 = shock, rbx = hybrid
	mov %rdi, %r12
	mov %rsi, %r13
	mov %rdx, %r15
	mov %rcx, %rbx
	mov %r8, %r14
	# stack: 0 tiny, 8 smalldens, 16 smallpres, 24 cvisc, 416 flat coef,
	# 40 bufA (64B), 104 bufB (64B), 168 left-face (64B),
	# 232 UL(5), 280 FL(5), 328 UR(5), 376 FR(5)
	vmovsd %xmm0, (%rsp)
	vmovsd %xmm1, 8(%rsp)
	vmovsd %xmm2, 16(%rsp)
	vmovsd %xmm3, 24(%rsp)
	lea 40(%rsp), %r8		# r8 = previous right-face state
	lea 104(%rsp), %r9		# r9 = this cell's right-face state
	mov $-1, %r10			# r10 = c
.Lloop:
	imul $56, %r10, %rax
	lea (%r13,%rax), %r11		# r11 = q + 56*c  (cell c base = r11+168)
	imul $40, %r10, %rdi		# flux byte offset for face c

	# ---------------- 1. flattening coefficient ----------------
	vmovsd 256(%r11), %xmm0		# p(c+1)
	vsubsd 144(%r11), %xmm0, %xmm0	# p(c+1)-p(c-1)
	vandpd .Labs(%rip), %xmm0, %xmm0 # d
	vmovsd 208(%r11), %xmm2		# gamma(c)
	vmulsd 200(%r11), %xmm2, %xmm2	# gamma*p(c)
	vdivsd %xmm2, %xmm0, %xmm2	# z = d/(gamma*p)
	vmovsd 312(%r11), %xmm1		# p(c+2)
	vsubsd 88(%r11), %xmm1, %xmm1
	vandpd .Labs(%rip), %xmm1, %xmm1
	vmaxsd .Leps99(%rip), %xmm1, %xmm1
	vdivsd %xmm1, %xmm0, %xmm0	# b = d/max(|dp2|,1e-99)
	vmovsd .Lc085(%rip), %xmm3
	vsubsd %xmm0, %xmm3, %xmm3	# 0.85-b
	vdivsd .Lc010(%rip), %xmm3, %xmm3
	vxorpd %xmm4, %xmm4, %xmm4
	vmaxsd %xmm4, %xmm3, %xmm3
	vminsd .Lone(%rip), %xmm3, %xmm3 # clamp 0..1
	vmovsd .Lc075(%rip), %xmm5
	vsubsd %xmm2, %xmm5, %xmm5	# 0.75-z
	vdivsd .Lchalf(%rip), %xmm5, %xmm5
	vminsd .Lone(%rip), %xmm5, %xmm5 # cap at 1
	vmaxsd %xmm5, %xmm3, %xmm6
	vminsd .Lone(%rip), %xmm6, %xmm6
	vmovsd 232(%r11), %xmm5		# u(c+1)
	vcomisd 176(%r11), %xmm5	# cmp with u(c)
	jb .Lcoefok
	vmovsd .Lone(%rip), %xmm6	# u(c+1) >= u(c)  ->  coefficient = 1
.Lcoefok:
	vmovsd %xmm6, 416(%rsp)		# save flattening coefficient

	# ---------------- 2a. WENO for vars 0..3 (rho,u,v,w) --------
	# ymm7=S0 ymm8=S1 ymm1=S2 ymm9=S3 ymm10=S4 (cells c-2..c+2), lane j = var j
	vmovupd 56(%r11), %ymm7
	vmovupd 112(%r11), %ymm8
	vmovupd 168(%r11), %ymm1
	vmovupd 224(%r11), %ymm9
	vmovupd 280(%r11), %ymm10
	# b1
	vaddpd %ymm8, %ymm8, %ymm0
	vsubpd %ymm0, %ymm7, %ymm2
	vaddpd %ymm1, %ymm2, %ymm2
	vmulpd %ymm2, %ymm2, %ymm2
	vmulpd .Lv1312(%rip), %ymm2, %ymm2
	vaddpd %ymm0, %ymm0, %ymm11
	vsubpd %ymm11, %ymm7, %ymm12
	vmulpd .Lv3(%rip), %ymm1, %ymm11
	vaddpd %ymm11, %ymm12, %ymm12
	vmulpd %ymm12, %ymm12, %ymm12
	vmulpd .Lv025(%rip), %ymm12, %ymm12
	vaddpd %ymm12, %ymm2, %ymm5	# b1
	# b2
	vaddpd %ymm1, %ymm1, %ymm0
	vsubpd %ymm0, %ymm8, %ymm2
	vaddpd %ymm9, %ymm2, %ymm2
	vmulpd %ymm2, %ymm2, %ymm2
	vmulpd .Lv1312(%rip), %ymm2, %ymm2
	vsubpd %ymm9, %ymm8, %ymm11
	vmulpd %ymm11, %ymm11, %ymm11
	vmulpd .Lv025(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm2, %ymm6	# b2
	# b3
	vaddpd %ymm9, %ymm9, %ymm0
	vsubpd %ymm0, %ymm1, %ymm2
	vaddpd %ymm10, %ymm2, %ymm2
	vmulpd %ymm2, %ymm2, %ymm2
	vmulpd .Lv1312(%rip), %ymm2, %ymm2
	vmulpd .Lv3(%rip), %ymm1, %ymm11
	vaddpd %ymm0, %ymm0, %ymm12	# 4 s3
	vsubpd %ymm12, %ymm11, %ymm11	# 3s2-4s3
	vaddpd %ymm10, %ymm11, %ymm11	# +s4
	vmulpd %ymm11, %ymm11, %ymm11
	vmulpd .Lv025(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm2, %ymm14	# b3
	# c1,c2,c3 = 1 + |b1-b3|/(b+1e-36)
	vsubpd %ymm14, %ymm5, %ymm0
	vandpd .Lvabs(%rip), %ymm0, %ymm0
	vaddpd .Lveps36(%rip), %ymm5, %ymm2
	vdivpd %ymm2, %ymm0, %ymm5
	vaddpd .Lvone(%rip), %ymm5, %ymm5
	vaddpd .Lveps36(%rip), %ymm6, %ymm2
	vdivpd %ymm2, %ymm0, %ymm6
	vaddpd .Lvone(%rip), %ymm6, %ymm6
	vaddpd .Lveps36(%rip), %ymm14, %ymm2
	vdivpd %ymm2, %ymm0, %ymm14
	vaddpd .Lvone(%rip), %ymm14, %ymm14
	# right stencils P1,P2,P3 (/6)
	vaddpd %ymm7, %ymm7, %ymm2
	vmulpd .Lv7(%rip), %ymm8, %ymm3
	vsubpd %ymm3, %ymm2, %ymm2
	vmulpd .Lv11(%rip), %ymm1, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vmulpd .Lvsix(%rip), %ymm2, %ymm2	# P1
	vmulpd .Lv5(%rip), %ymm1, %ymm3
	vaddpd %ymm9, %ymm9, %ymm11
	vsubpd %ymm8, %ymm3, %ymm3
	vaddpd %ymm11, %ymm3, %ymm3
	vmulpd .Lvsix(%rip), %ymm3, %ymm3	# P2
	vaddpd %ymm1, %ymm1, %ymm11
	vmulpd .Lv5(%rip), %ymm9, %ymm12
	vsubpd %ymm10, %ymm12, %ymm12
	vaddpd %ymm12, %ymm11, %ymm11
	vmulpd .Lvsix(%rip), %ymm11, %ymm11	# P3
	# right value (weights 0.1c1,0.6c2,0.3c3 normalised)
	vmulpd %ymm2, %ymm5, %ymm12
	vmulpd .Lvw01(%rip), %ymm12, %ymm12
	vmulpd %ymm3, %ymm6, %ymm13
	vmulpd .Lvw06(%rip), %ymm13, %ymm13
	vaddpd %ymm13, %ymm12, %ymm12
	vmulpd %ymm11, %ymm14, %ymm13
	vmulpd .Lvw03(%rip), %ymm13, %ymm13
	vaddpd %ymm13, %ymm12, %ymm12
	vmulpd .Lvw01(%rip), %ymm5, %ymm13
	vmulpd .Lvw06(%rip), %ymm6, %ymm2
	vaddpd %ymm2, %ymm13, %ymm13
	vmulpd .Lvw03(%rip), %ymm14, %ymm2
	vaddpd %ymm2, %ymm13, %ymm13
	vdivpd %ymm13, %ymm12, %ymm12		# vR
	# left stencils Q1,Q2,Q3 (/6)
	vmulpd .Lv5(%rip), %ymm8, %ymm2
	vaddpd %ymm1, %ymm1, %ymm0
	vsubpd %ymm7, %ymm2, %ymm2
	vaddpd %ymm0, %ymm2, %ymm2
	vmulpd .Lvsix(%rip), %ymm2, %ymm2	# Q1
	vaddpd %ymm8, %ymm8, %ymm0
	vmulpd .Lv5(%rip), %ymm1, %ymm15
	vaddpd %ymm15, %ymm0, %ymm0
	vsubpd %ymm9, %ymm0, %ymm0
	vmulpd .Lvsix(%rip), %ymm0, %ymm0	# Q2
	vmulpd .Lv11(%rip), %ymm1, %ymm15
	vmulpd .Lv7(%rip), %ymm9, %ymm3
	vaddpd %ymm10, %ymm10, %ymm11
	vsubpd %ymm3, %ymm15, %ymm15
	vaddpd %ymm11, %ymm15, %ymm3
	vmulpd .Lvsix(%rip), %ymm3, %ymm3	# Q3
	# left value (weights 0.3c1,0.6c2,0.1c3 normalised)
	vmulpd %ymm2, %ymm5, %ymm15
	vmulpd .Lvw03(%rip), %ymm15, %ymm15
	vmulpd %ymm0, %ymm6, %ymm11
	vmulpd .Lvw06(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm15, %ymm15
	vmulpd %ymm3, %ymm14, %ymm11
	vmulpd .Lvw01(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm15, %ymm15
	vmulpd .Lvw03(%rip), %ymm5, %ymm11
	vmulpd .Lvw06(%rip), %ymm6, %ymm2
	vaddpd %ymm2, %ymm11, %ymm11
	vmulpd .Lvw01(%rip), %ymm14, %ymm2
	vaddpd %ymm2, %ymm11, %ymm11
	vdivpd %ymm11, %ymm15, %ymm15		# vL
	# flattening mix: v = coef*v + (1-coef)*S2
	vbroadcastsd 416(%rsp), %ymm5
	vmovapd .Lvone(%rip), %ymm0
	vsubpd %ymm5, %ymm0, %ymm3
	vmulpd %ymm5, %ymm12, %ymm2
	vmulpd %ymm1, %ymm3, %ymm0
	vaddpd %ymm0, %ymm2, %ymm12
	vmulpd %ymm5, %ymm15, %ymm2
	vaddpd %ymm0, %ymm2, %ymm15
	# extrema fix: if (vR-S2)*(vL-S2) >= 0 -> both = S2
	vsubpd %ymm1, %ymm12, %ymm2
	vsubpd %ymm1, %ymm15, %ymm0
	vmulpd %ymm0, %ymm2, %ymm2
	vcmpgepd .Lvzero(%rip), %ymm2, %ymm2
	vblendvpd %ymm2, %ymm1, %ymm12, %ymm12
	vblendvpd %ymm2, %ymm1, %ymm15, %ymm15
	# store right state (vars 0..3 in bytes 0..31) and left state
	vmovupd %ymm12, (%r9)
	vmovupd %ymm15, 168(%rsp)
	# density floors
	vmovsd (%r9), %xmm0
	vmaxsd 8(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, (%r9)
	vmovsd 168(%rsp), %xmm0
	vmaxsd 8(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, 168(%rsp)

	# ---------------- 2b. WENO for vars 4..6 (p,gamma,e) --------
	# lane 0 = p, lane 1 = gamma, lane 2 = e for cells c-2..c+2
	vmovupd 88(%r11), %xmm0
	vmovsd 104(%r11), %xmm2
	vinsertf128 $0, %xmm0, %ymm7, %ymm7
	vinsertf128 $1, %xmm2, %ymm7, %ymm7	# S0b
	vmovupd 144(%r11), %xmm0
	vmovsd 160(%r11), %xmm2
	vinsertf128 $0, %xmm0, %ymm8, %ymm8
	vinsertf128 $1, %xmm2, %ymm8, %ymm8	# S1b
	vmovupd 200(%r11), %xmm0
	vmovsd 216(%r11), %xmm2
	vinsertf128 $0, %xmm0, %ymm1, %ymm1
	vinsertf128 $1, %xmm2, %ymm1, %ymm1	# S2b
	vmovupd 256(%r11), %xmm0
	vmovsd 272(%r11), %xmm2
	vinsertf128 $0, %xmm0, %ymm9, %ymm9
	vinsertf128 $1, %xmm2, %ymm9, %ymm9	# S3b
	vmovupd 312(%r11), %xmm0
	vmovsd 328(%r11), %xmm2
	vinsertf128 $0, %xmm0, %ymm10, %ymm10
	vinsertf128 $1, %xmm2, %ymm10, %ymm10	# S4b
	# b1
	vaddpd %ymm8, %ymm8, %ymm0
	vsubpd %ymm0, %ymm7, %ymm2
	vaddpd %ymm1, %ymm2, %ymm2
	vmulpd %ymm2, %ymm2, %ymm2
	vmulpd .Lv1312(%rip), %ymm2, %ymm2
	vaddpd %ymm0, %ymm0, %ymm11
	vsubpd %ymm11, %ymm7, %ymm12
	vmulpd .Lv3(%rip), %ymm1, %ymm11
	vaddpd %ymm11, %ymm12, %ymm12
	vmulpd %ymm12, %ymm12, %ymm12
	vmulpd .Lv025(%rip), %ymm12, %ymm12
	vaddpd %ymm12, %ymm2, %ymm5	# b1
	# b2
	vaddpd %ymm1, %ymm1, %ymm0
	vsubpd %ymm0, %ymm8, %ymm2
	vaddpd %ymm9, %ymm2, %ymm2
	vmulpd %ymm2, %ymm2, %ymm2
	vmulpd .Lv1312(%rip), %ymm2, %ymm2
	vsubpd %ymm9, %ymm8, %ymm11
	vmulpd %ymm11, %ymm11, %ymm11
	vmulpd .Lv025(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm2, %ymm6	# b2
	# b3
	vaddpd %ymm9, %ymm9, %ymm0
	vsubpd %ymm0, %ymm1, %ymm2
	vaddpd %ymm10, %ymm2, %ymm2
	vmulpd %ymm2, %ymm2, %ymm2
	vmulpd .Lv1312(%rip), %ymm2, %ymm2
	vmulpd .Lv3(%rip), %ymm1, %ymm11
	vaddpd %ymm0, %ymm0, %ymm12
	vsubpd %ymm12, %ymm11, %ymm11
	vaddpd %ymm10, %ymm11, %ymm11
	vmulpd %ymm11, %ymm11, %ymm11
	vmulpd .Lv025(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm2, %ymm14	# b3
	# c1,c2,c3
	vsubpd %ymm14, %ymm5, %ymm0
	vandpd .Lvabs(%rip), %ymm0, %ymm0
	vaddpd .Lveps36(%rip), %ymm5, %ymm2
	vdivpd %ymm2, %ymm0, %ymm5
	vaddpd .Lvone(%rip), %ymm5, %ymm5
	vaddpd .Lveps36(%rip), %ymm6, %ymm2
	vdivpd %ymm2, %ymm0, %ymm6
	vaddpd .Lvone(%rip), %ymm6, %ymm6
	vaddpd .Lveps36(%rip), %ymm14, %ymm2
	vdivpd %ymm2, %ymm0, %ymm14
	vaddpd .Lvone(%rip), %ymm14, %ymm14
	# right stencils
	vaddpd %ymm7, %ymm7, %ymm2
	vmulpd .Lv7(%rip), %ymm8, %ymm3
	vsubpd %ymm3, %ymm2, %ymm2
	vmulpd .Lv11(%rip), %ymm1, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	vmulpd .Lvsix(%rip), %ymm2, %ymm2	# P1
	vmulpd .Lv5(%rip), %ymm1, %ymm3
	vaddpd %ymm9, %ymm9, %ymm11
	vsubpd %ymm8, %ymm3, %ymm3
	vaddpd %ymm11, %ymm3, %ymm3
	vmulpd .Lvsix(%rip), %ymm3, %ymm3	# P2
	vaddpd %ymm1, %ymm1, %ymm11
	vmulpd .Lv5(%rip), %ymm9, %ymm12
	vsubpd %ymm10, %ymm12, %ymm12
	vaddpd %ymm12, %ymm11, %ymm11
	vmulpd .Lvsix(%rip), %ymm11, %ymm11	# P3
	# right value
	vmulpd %ymm2, %ymm5, %ymm12
	vmulpd .Lvw01(%rip), %ymm12, %ymm12
	vmulpd %ymm3, %ymm6, %ymm13
	vmulpd .Lvw06(%rip), %ymm13, %ymm13
	vaddpd %ymm13, %ymm12, %ymm12
	vmulpd %ymm11, %ymm14, %ymm13
	vmulpd .Lvw03(%rip), %ymm13, %ymm13
	vaddpd %ymm13, %ymm12, %ymm12
	vmulpd .Lvw01(%rip), %ymm5, %ymm13
	vmulpd .Lvw06(%rip), %ymm6, %ymm2
	vaddpd %ymm2, %ymm13, %ymm13
	vmulpd .Lvw03(%rip), %ymm14, %ymm2
	vaddpd %ymm2, %ymm13, %ymm13
	vdivpd %ymm13, %ymm12, %ymm12		# vRb
	# left stencils
	vmulpd .Lv5(%rip), %ymm8, %ymm2
	vaddpd %ymm1, %ymm1, %ymm0
	vsubpd %ymm7, %ymm2, %ymm2
	vaddpd %ymm0, %ymm2, %ymm2
	vmulpd .Lvsix(%rip), %ymm2, %ymm2	# Q1
	vaddpd %ymm8, %ymm8, %ymm0
	vmulpd .Lv5(%rip), %ymm1, %ymm15
	vaddpd %ymm15, %ymm0, %ymm0
	vsubpd %ymm9, %ymm0, %ymm0
	vmulpd .Lvsix(%rip), %ymm0, %ymm0	# Q2
	vmulpd .Lv11(%rip), %ymm1, %ymm15
	vmulpd .Lv7(%rip), %ymm9, %ymm3
	vaddpd %ymm10, %ymm10, %ymm11
	vsubpd %ymm3, %ymm15, %ymm15
	vaddpd %ymm11, %ymm15, %ymm3
	vmulpd .Lvsix(%rip), %ymm3, %ymm3	# Q3
	# left value
	vmulpd %ymm2, %ymm5, %ymm15
	vmulpd .Lvw03(%rip), %ymm15, %ymm15
	vmulpd %ymm0, %ymm6, %ymm11
	vmulpd .Lvw06(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm15, %ymm15
	vmulpd %ymm3, %ymm14, %ymm11
	vmulpd .Lvw01(%rip), %ymm11, %ymm11
	vaddpd %ymm11, %ymm15, %ymm15
	vmulpd .Lvw03(%rip), %ymm5, %ymm11
	vmulpd .Lvw06(%rip), %ymm6, %ymm2
	vaddpd %ymm2, %ymm11, %ymm11
	vmulpd .Lvw01(%rip), %ymm14, %ymm2
	vaddpd %ymm2, %ymm11, %ymm11
	vdivpd %ymm11, %ymm15, %ymm15		# vLb
	# flattening mix
	vbroadcastsd 416(%rsp), %ymm5
	vmovapd .Lvone(%rip), %ymm0
	vsubpd %ymm5, %ymm0, %ymm3
	vmulpd %ymm5, %ymm12, %ymm2
	vmulpd %ymm1, %ymm3, %ymm0
	vaddpd %ymm0, %ymm2, %ymm12
	vmulpd %ymm5, %ymm15, %ymm2
	vaddpd %ymm0, %ymm2, %ymm15
	# extrema fix
	vsubpd %ymm1, %ymm12, %ymm2
	vsubpd %ymm1, %ymm15, %ymm0
	vmulpd %ymm0, %ymm2, %ymm2
	vcmpgepd .Lvzero(%rip), %ymm2, %ymm2
	vblendvpd %ymm2, %ymm1, %ymm12, %ymm12
	vblendvpd %ymm2, %ymm1, %ymm15, %ymm15
	# store p,g (16 bytes) and e (8 bytes) into face states
	vextractf128 $0, %ymm12, %xmm3
	vmovupd %xmm3, 32(%r9)			# right p at +32, g at +40
	vextractf128 $1, %ymm12, %xmm3
	vmovsd %xmm3, 48(%r9)			# right e at +48
	vextractf128 $0, %ymm15, %xmm3
	vmovupd %xmm3, 200(%rsp)		# left p, g
	vextractf128 $1, %ymm15, %xmm3
	vmovsd %xmm3, 216(%rsp)			# left e
	# pressure floors
	vmovsd 32(%r9), %xmm0
	vmaxsd 16(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, 32(%r9)
	vmovsd 200(%rsp), %xmm0
	vmaxsd 16(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, 200(%rsp)

	test %r10, %r10
	js .Lswap			# c == -1: no face yet

	# ---------------- 3. Riemann solve at face c ----------------------
	# left  state: (%r8)      right state: 168(%rsp)
	vmovsd (%r8), %xmm0		# rhoL
	vminsd 32(%r8), %xmm0, %xmm0
	vminsd 168(%rsp), %xmm0, %xmm0	# rhoR
	vminsd 200(%rsp), %xmm0, %xmm0	# pR
	vcomisd (%rsp), %xmm0		# vs tiny
	jb .Lzeroflux
	# conserved U and physical flux F of left state
	vmovsd 8(%r8), %xmm1		# uL
	vmovsd 16(%r8), %xmm2
	vmovsd 24(%r8), %xmm3
	vmovsd 32(%r8), %xmm4		# pL
	vmovsd 48(%r8), %xmm6		# eL
	vmovsd (%r8), %xmm0
	vmovsd %xmm0, 232(%rsp)		# UL0
	vmulsd %xmm1, %xmm0, %xmm7
	vmovsd %xmm7, 240(%rsp)		# UL1 = rho u
	vmulsd %xmm2, %xmm0, %xmm7
	vmovsd %xmm7, 248(%rsp)		# UL2
	vmulsd %xmm3, %xmm0, %xmm7
	vmovsd %xmm7, 256(%rsp)		# UL3
	vmulsd %xmm1, %xmm1, %xmm7
	vmulsd %xmm2, %xmm2, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd %xmm3, %xmm3, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd .Lchalf(%rip), %xmm0, %xmm8
	vmulsd %xmm8, %xmm7, %xmm7
	vaddsd %xmm6, %xmm7, %xmm7
	vmovsd %xmm7, 264(%rsp)		# UL4
	vmovsd 240(%rsp), %xmm9
	vmovsd %xmm9, 280(%rsp)		# FL0 = rho*u
	vmulsd %xmm1, %xmm9, %xmm9
	vaddsd %xmm4, %xmm9, %xmm9
	vmovsd %xmm9, 288(%rsp)		# FL1 = rho u^2 + p
	vmovsd 248(%rsp), %xmm10
	vmulsd %xmm1, %xmm10, %xmm10
	vmovsd %xmm10, 296(%rsp)	# FL2
	vmovsd 256(%rsp), %xmm11
	vmulsd %xmm1, %xmm11, %xmm11
	vmovsd %xmm11, 304(%rsp)	# FL3
	vmovsd 264(%rsp), %xmm12
	vaddsd %xmm4, %xmm12, %xmm12
	vmulsd %xmm1, %xmm12, %xmm12
	vmovsd %xmm12, 312(%rsp)	# FL4
	# conserved U and physical flux F of right state
	vmovsd 176(%rsp), %xmm1		# uR
	vmovsd 184(%rsp), %xmm2
	vmovsd 192(%rsp), %xmm3
	vmovsd 200(%rsp), %xmm4		# pR
	vmovsd 216(%rsp), %xmm6		# eR
	vmovsd 168(%rsp), %xmm0
	vmovsd %xmm0, 328(%rsp)		# UR0
	vmulsd %xmm1, %xmm0, %xmm7
	vmovsd %xmm7, 336(%rsp)		# UR1
	vmulsd %xmm2, %xmm0, %xmm7
	vmovsd %xmm7, 344(%rsp)		# UR2
	vmulsd %xmm3, %xmm0, %xmm7
	vmovsd %xmm7, 352(%rsp)		# UR3
	vmulsd %xmm1, %xmm1, %xmm7
	vmulsd %xmm2, %xmm2, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd %xmm3, %xmm3, %xmm8
	vaddsd %xmm8, %xmm7, %xmm7
	vmulsd .Lchalf(%rip), %xmm0, %xmm8
	vmulsd %xmm8, %xmm7, %xmm7
	vaddsd %xmm6, %xmm7, %xmm7
	vmovsd %xmm7, 360(%rsp)		# UR4
	vmovsd 336(%rsp), %xmm9
	vmovsd %xmm9, 376(%rsp)		# FR0 = rho*u
	vmulsd %xmm1, %xmm9, %xmm9
	vaddsd %xmm4, %xmm9, %xmm9
	vmovsd %xmm9, 384(%rsp)		# FR1
	vmovsd 344(%rsp), %xmm10
	vmulsd %xmm1, %xmm10, %xmm10
	vmovsd %xmm10, 392(%rsp)	# FR2
	vmovsd 352(%rsp), %xmm11
	vmulsd %xmm1, %xmm11, %xmm11
	vmovsd %xmm11, 400(%rsp)	# FR3
	vmovsd 360(%rsp), %xmm12
	vaddsd %xmm4, %xmm12, %xmm12
	vmulsd %xmm1, %xmm12, %xmm12
	vmovsd %xmm12, 408(%rsp)	# FR4
	# sound speeds (Davis) -> SL=xmm15, SR=xmm14
	vmovsd 40(%r8), %xmm13
	vmulsd 32(%r8), %xmm13, %xmm13
	vdivsd (%r8), %xmm13, %xmm13
	vsqrtsd %xmm13, %xmm13, %xmm13	# csL
	vmovsd 208(%rsp), %xmm14
	vmulsd 200(%rsp), %xmm14, %xmm14
	vdivsd 168(%rsp), %xmm14, %xmm14
	vsqrtsd %xmm14, %xmm14, %xmm14	# csR
	vmovsd 8(%r8), %xmm15
	vsubsd %xmm13, %xmm15, %xmm15	# uL-csL
	vsubsd %xmm14, %xmm1, %xmm0	# uR-csR
	vminsd %xmm0, %xmm15, %xmm15	# SL
	vmovsd 8(%r8), %xmm0
	vaddsd %xmm13, %xmm0, %xmm0	# uL+csL
	vaddsd %xmm14, %xmm1, %xmm1	# uR+csR
	vmaxsd %xmm1, %xmm0, %xmm14	# SR
	vxorpd %xmm0, %xmm0, %xmm0
	# hybrid?
	test %rbx, %rbx
	jz .Lstd
	mov (%r15,%r10,8), %rax		# shock flag of cell c-1
	or 8(%r15,%r10,8), %rax		# shock flag of cell c
	jz .Lstd
	vcomisd %xmm0, %xmm15		# SL > 0 ?
	ja .LcopyFL
	vcomisd %xmm0, %xmm14		# SR < 0 ?
	jb .LcopyFR
	# HLL (hybrid) average
	vsubsd %xmm15, %xmm14, %xmm5	# SR-SL
	vmulsd %xmm15, %xmm14, %xmm6	# SR*SL
	vmulsd 280(%rsp), %xmm14, %xmm1
	vmulsd 376(%rsp), %xmm15, %xmm2
	vmovsd 328(%rsp), %xmm3
	vsubsd 232(%rsp), %xmm3, %xmm3
	vmulsd %xmm6, %xmm3, %xmm3
	vsubsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm3, %xmm1, %xmm1
	vdivsd %xmm5, %xmm1, %xmm1
	vmovsd %xmm1, (%r14,%rdi)
	vmulsd 288(%rsp), %xmm14, %xmm1
	vmulsd 384(%rsp), %xmm15, %xmm2
	vmovsd 336(%rsp), %xmm3
	vsubsd 240(%rsp), %xmm3, %xmm3
	vmulsd %xmm6, %xmm3, %xmm3
	vsubsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm3, %xmm1, %xmm1
	vdivsd %xmm5, %xmm1, %xmm1
	vmovsd %xmm1, 8(%r14,%rdi)
	vmulsd 296(%rsp), %xmm14, %xmm1
	vmulsd 392(%rsp), %xmm15, %xmm2
	vmovsd 344(%rsp), %xmm3
	vsubsd 248(%rsp), %xmm3, %xmm3
	vmulsd %xmm6, %xmm3, %xmm3
	vsubsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm3, %xmm1, %xmm1
	vdivsd %xmm5, %xmm1, %xmm1
	vmovsd %xmm1, 16(%r14,%rdi)
	vmulsd 304(%rsp), %xmm14, %xmm1
	vmulsd 400(%rsp), %xmm15, %xmm2
	vmovsd 352(%rsp), %xmm3
	vsubsd 256(%rsp), %xmm3, %xmm3
	vmulsd %xmm6, %xmm3, %xmm3
	vsubsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm3, %xmm1, %xmm1
	vdivsd %xmm5, %xmm1, %xmm1
	vmovsd %xmm1, 24(%r14,%rdi)
	vmulsd 312(%rsp), %xmm14, %xmm1
	vmulsd 408(%rsp), %xmm15, %xmm2
	vmovsd 360(%rsp), %xmm3
	vsubsd 264(%rsp), %xmm3, %xmm3
	vmulsd %xmm6, %xmm3, %xmm3
	vsubsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm3, %xmm1, %xmm1
	vdivsd %xmm5, %xmm1, %xmm1
	vmovsd %xmm1, 32(%r14,%rdi)
	jmp .Lvisc
.Lstd:
	vcomisd %xmm0, %xmm15		# SL >= 0 ?
	jae .LcopyFL
	vcomisd %xmm0, %xmm14		# SR < 0 ?
	jb .LcopyFR
	# HLLC
	vsubsd 8(%r8), %xmm15, %xmm1	# SL-uL
	vmulsd (%r8), %xmm1, %xmm1	# mL
	vsubsd 176(%rsp), %xmm14, %xmm2	# SR-uR
	vmulsd 168(%rsp), %xmm2, %xmm2	# mR
	vmulsd 176(%rsp), %xmm2, %xmm3	# mR*uR
	vmulsd 8(%r8), %xmm1, %xmm4	# mL*uL
	vsubsd %xmm4, %xmm3, %xmm3
	vaddsd 32(%r8), %xmm3, %xmm3	# +pL
	vsubsd 200(%rsp), %xmm3, %xmm3	# -pR
	vsubsd %xmm1, %xmm2, %xmm4	# mR-mL
	vdivsd %xmm4, %xmm3, %xmm3	# qs
	vsubsd 8(%r8), %xmm3, %xmm4	# qs-uL
	vmulsd %xmm1, %xmm4, %xmm4	# *mL
	vaddsd 32(%r8), %xmm4, %xmm4	# ps
	vcomisd %xmm0, %xmm3		# qs >= 0 ?
	jb .LuseR
.LuseL:
	vmovsd %xmm15, %xmm5, %xmm5	# S = SL
	vmovsd 8(%r8), %xmm6		# u
	vmovsd (%r8), %xmm7		# rho
	vmovsd 32(%r8), %xmm8		# p
	vmovsd 16(%r8), %xmm9		# v
	vmovsd 24(%r8), %xmm10		# w
	vmovsd 264(%rsp), %xmm11	# E
	lea 280(%rsp), %rax		# F
	lea 232(%rsp), %rsi		# U
	jmp .Lstar
.LuseR:
	vmovsd %xmm14, %xmm5, %xmm5	# S = SR
	vmovsd 176(%rsp), %xmm6
	vmovsd 168(%rsp), %xmm7
	vmovsd 200(%rsp), %xmm8
	vmovsd 184(%rsp), %xmm9
	vmovsd 192(%rsp), %xmm10
	vmovsd 360(%rsp), %xmm11
	lea 376(%rsp), %rax
	lea 328(%rsp), %rsi
.Lstar:
	vsubsd %xmm6, %xmm5, %xmm12	# k = S-u
	vsubsd %xmm3, %xmm5, %xmm13	# d = S-qs
	vmulsd %xmm12, %xmm7, %xmm14	# rho*k
	vdivsd %xmm13, %xmm14, %xmm14	# st0
	vmulsd %xmm3, %xmm14, %xmm15	# st1 = st0*qs
	vmulsd %xmm9, %xmm14, %xmm0	# st2
	vmulsd %xmm10, %xmm14, %xmm1	# st3
	vmulsd %xmm12, %xmm11, %xmm2	# E*k
	vmulsd %xmm3, %xmm4, %xmm4	# ps*qs
	vaddsd %xmm4, %xmm2, %xmm2
	vmulsd %xmm6, %xmm8, %xmm3	# p*u
	vsubsd %xmm3, %xmm2, %xmm2
	vdivsd %xmm13, %xmm2, %xmm2	# st4
	vsubsd (%rsi), %xmm14, %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vaddsd (%rax), %xmm3, %xmm3
	vmovsd %xmm3, (%r14,%rdi)
	vsubsd 8(%rsi), %xmm15, %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vaddsd 8(%rax), %xmm3, %xmm3
	vmovsd %xmm3, 8(%r14,%rdi)
	vsubsd 16(%rsi), %xmm0, %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vaddsd 16(%rax), %xmm3, %xmm3
	vmovsd %xmm3, 16(%r14,%rdi)
	vsubsd 24(%rsi), %xmm1, %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vaddsd 24(%rax), %xmm3, %xmm3
	vmovsd %xmm3, 24(%r14,%rdi)
	vsubsd 32(%rsi), %xmm2, %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vaddsd 32(%rax), %xmm3, %xmm3
	vmovsd %xmm3, 32(%r14,%rdi)
	jmp .Lvisc
.LcopyFL:
	vmovups 280(%rsp), %xmm1
	vmovups %xmm1, (%r14,%rdi)
	vmovups 296(%rsp), %xmm1
	vmovups %xmm1, 16(%r14,%rdi)
	vmovsd 312(%rsp), %xmm1
	vmovsd %xmm1, 32(%r14,%rdi)
	jmp .Lvisc
.LcopyFR:
	vmovups 376(%rsp), %xmm1
	vmovups %xmm1, (%r14,%rdi)
	vmovups 392(%rsp), %xmm1
	vmovups %xmm1, 16(%r14,%rdi)
	vmovsd 408(%rsp), %xmm1
	vmovsd %xmm1, 32(%r14,%rdi)
	jmp .Lvisc
.Lzeroflux:
	vxorpd %xmm1, %xmm1, %xmm1
	vmovups %xmm1, (%r14,%rdi)
	vmovups %xmm1, 16(%r14,%rdi)
	vmovsd %xmm1, 32(%r14,%rdi)
	# ---------------- 4. viscosity (also for zeroed fluxes) -----------
.Lvisc:
	vmovsd 24(%rsp), %xmm0		# cvisc
	vxorpd %xmm1, %xmm1, %xmm1
	vcomisd %xmm1, %xmm0
	je .Lswap
	vmovsd 120(%r11), %xmm2		# uA (cell c-1)
	vsubsd 176(%r11), %xmm2, %xmm2	# uA - uB
	vmaxsd %xmm1, %xmm2, %xmm2
	vmulsd %xmm0, %xmm2, %xmm2	# nu
	vmovsd 120(%r11), %xmm3
	vmulsd %xmm3, %xmm3, %xmm3
	vmovsd 128(%r11), %xmm4
	vmulsd %xmm4, %xmm4, %xmm4
	vaddsd %xmm4, %xmm3, %xmm3
	vmovsd 136(%r11), %xmm4
	vmulsd %xmm4, %xmm4, %xmm4
	vaddsd %xmm4, %xmm3, %xmm3
	vmovsd 112(%r11), %xmm5
	vmulsd .Lchalf(%rip), %xmm5, %xmm5
	vmulsd %xmm5, %xmm3, %xmm3
	vaddsd 160(%r11), %xmm3, %xmm3	# EA
	vmovsd 176(%r11), %xmm4
	vmulsd %xmm4, %xmm4, %xmm4
	vmovsd 184(%r11), %xmm5
	vmulsd %xmm5, %xmm5, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd 192(%r11), %xmm5
	vmulsd %xmm5, %xmm5, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd 168(%r11), %xmm5
	vmulsd .Lchalf(%rip), %xmm5, %xmm5
	vmulsd %xmm5, %xmm4, %xmm4
	vaddsd 216(%r11), %xmm4, %xmm4	# EB
	vmovsd 112(%r11), %xmm6
	vsubsd 168(%r11), %xmm6, %xmm6
	vmulsd %xmm2, %xmm6, %xmm6
	vaddsd (%r14,%rdi), %xmm6, %xmm6
	vmovsd %xmm6, (%r14,%rdi)
	vmovsd 112(%r11), %xmm6
	vmulsd 120(%r11), %xmm6, %xmm6
	vmovsd 168(%r11), %xmm7
	vmulsd 176(%r11), %xmm7, %xmm7
	vsubsd %xmm7, %xmm6, %xmm6
	vmulsd %xmm2, %xmm6, %xmm6
	vaddsd 8(%r14,%rdi), %xmm6, %xmm6
	vmovsd %xmm6, 8(%r14,%rdi)
	vmovsd 112(%r11), %xmm6
	vmulsd 128(%r11), %xmm6, %xmm6
	vmovsd 168(%r11), %xmm7
	vmulsd 184(%r11), %xmm7, %xmm7
	vsubsd %xmm7, %xmm6, %xmm6
	vmulsd %xmm2, %xmm6, %xmm6
	vaddsd 16(%r14,%rdi), %xmm6, %xmm6
	vmovsd %xmm6, 16(%r14,%rdi)
	vmovsd 112(%r11), %xmm6
	vmulsd 136(%r11), %xmm6, %xmm6
	vmovsd 168(%r11), %xmm7
	vmulsd 192(%r11), %xmm7, %xmm7
	vsubsd %xmm7, %xmm6, %xmm6
	vmulsd %xmm2, %xmm6, %xmm6
	vaddsd 24(%r14,%rdi), %xmm6, %xmm6
	vmovsd %xmm6, 24(%r14,%rdi)
	vsubsd %xmm4, %xmm3, %xmm3
	vmulsd %xmm2, %xmm3, %xmm3
	vaddsd 32(%r14,%rdi), %xmm3, %xmm3
	vmovsd %xmm3, 32(%r14,%rdi)
.Lswap:
	mov %r8, %rax
	mov %r9, %r8
	mov %rax, %r9
	inc %r10
	cmp %r12, %r10
	jle .Lloop
	vzeroupper
	add $448, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	.size ni_faceflux, .-ni_faceflux
	.section .note.GNU-stack,"",@progbits
