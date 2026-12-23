	.text
	.globl ni_faceflux
	.type ni_faceflux, @function

# ---- frame slots (offsets from %rbp) ----
	.equ N,      -48
	.equ SHK,    -56
	.equ HYB,    -64
	.equ FLUXP,  -72
	.equ LEFTB,  -80
	.equ RIGHTB, -88
	.equ TINY,   -96
	.equ SMD,   -104
	.equ SMP,   -112
	.equ CVIS,  -120
	.equ M,     -128
	.equ SB1,   -136
	.equ SB2,   -144
	.equ SB3,   -152
	.equ SR1,   -160
	.equ SR2,   -168
	.equ SR3,   -176
	.equ SL1,   -184
	.equ SL2,   -192
	.equ SL3,   -200
	.equ SATAU, -208
	.equ SC1,   -216
	.equ SC2,   -224
	.equ SC3,   -232
	.equ SRR,   -240
	.equ SLL,   -248
	.equ cL,    -496
	.equ cR,    -504
	.equ SLs,   -512
	.equ SRs,   -520
	.equ lm,    -528
	.equ rm,    -536
	.equ qs,    -544
	.equ ps,    -552
	.equ Sk,    -560
	.equ NU,    -680
# face arrays (ascending, element i at base+8*i)
#   UL -320, UR -360, FL -400, FR -440, O -480
#   CA -600, CB -640

# ---- macros ----
	.macro BUILDUF P, UB, FB
	movsd 0(\P), %xmm0
	movsd 8(\P), %xmm1
	movsd 16(\P), %xmm2
	movsd 24(\P), %xmm3
	movsd 32(\P), %xmm4
	movapd %xmm0, %xmm5
	mulsd %xmm1, %xmm5          # rho*u
	movapd %xmm0, %xmm6
	mulsd %xmm2, %xmm6          # rho*v
	movapd %xmm0, %xmm7
	mulsd %xmm3, %xmm7          # rho*w
	movapd %xmm1, %xmm8
	mulsd %xmm1, %xmm8
	movapd %xmm2, %xmm9
	mulsd %xmm2, %xmm9
	addsd %xmm9, %xmm8
	movapd %xmm3, %xmm9
	mulsd %xmm3, %xmm9
	addsd %xmm9, %xmm8          # u^2+v^2+w^2
	movapd %xmm0, %xmm9
	mulsd C05(%rip), %xmm9      # 0.5*rho
	mulsd %xmm8, %xmm9
	addsd 48(\P), %xmm9         # + re  => E
	movsd %xmm0, (\UB)(%rbp)
	movsd %xmm5, (\UB+8)(%rbp)
	movsd %xmm6, (\UB+16)(%rbp)
	movsd %xmm7, (\UB+24)(%rbp)
	movsd %xmm9, (\UB+32)(%rbp)
	movsd %xmm5, (\FB)(%rbp)    # F0 = rho*u
	movapd %xmm5, %xmm10
	mulsd %xmm1, %xmm10
	addsd %xmm4, %xmm10         # F1 = (rho*u)*u + p
	movsd %xmm10, (\FB+8)(%rbp)
	movapd %xmm6, %xmm10
	mulsd %xmm1, %xmm10
	movsd %xmm10, (\FB+16)(%rbp)
	movapd %xmm7, %xmm10
	mulsd %xmm1, %xmm10
	movsd %xmm10, (\FB+24)(%rbp)
	movapd %xmm9, %xmm10
	addsd %xmm4, %xmm10
	mulsd %xmm1, %xmm10         # F4 = (E+p)*u
	movsd %xmm10, (\FB+32)(%rbp)
	.endm

	.macro CBUILD P, CB
	movsd 0(\P), %xmm0
	movsd 8(\P), %xmm1
	movsd 16(\P), %xmm3
	movsd 24(\P), %xmm5
	movsd %xmm0, (\CB)(%rbp)
	movapd %xmm0, %xmm2
	mulsd %xmm1, %xmm2
	movsd %xmm2, (\CB+8)(%rbp)
	movapd %xmm0, %xmm4
	mulsd %xmm3, %xmm4
	movsd %xmm4, (\CB+16)(%rbp)
	movapd %xmm0, %xmm6
	mulsd %xmm5, %xmm6
	movsd %xmm6, (\CB+24)(%rbp)
	movapd %xmm1, %xmm7
	mulsd %xmm1, %xmm7
	movapd %xmm3, %xmm8
	mulsd %xmm3, %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm5, %xmm8
	mulsd %xmm5, %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm0, %xmm8
	mulsd C05(%rip), %xmm8
	mulsd %xmm7, %xmm8
	addsd 48(\P), %xmm8
	movsd %xmm8, (\CB+32)(%rbp)
	.endm

	.macro COPY5 S, D
	movsd (\S)(%rbp), %xmm0
	movsd %xmm0, (\D)(%rbp)
	movsd (\S+8)(%rbp), %xmm0
	movsd %xmm0, (\D+8)(%rbp)
	movsd (\S+16)(%rbp), %xmm0
	movsd %xmm0, (\D+16)(%rbp)
	movsd (\S+24)(%rbp), %xmm0
	movsd %xmm0, (\D+24)(%rbp)
	movsd (\S+32)(%rbp), %xmm0
	movsd %xmm0, (\D+32)(%rbp)
	.endm

	.macro HYBV FLB, FRB, ULB, URB, OB
	movapd %xmm14, %xmm0
	mulsd (\FLB)(%rbp), %xmm0   # SR*FL
	movapd %xmm13, %xmm1
	mulsd (\FRB)(%rbp), %xmm1   # SL*FR
	subsd %xmm1, %xmm0
	movsd (\URB)(%rbp), %xmm2
	subsd (\ULB)(%rbp), %xmm2   # UR-UL
	mulsd %xmm15, %xmm2         # (SR*SL)*(UR-UL)
	addsd %xmm2, %xmm0
	divsd %xmm12, %xmm0        # /(SR-SL)
	movsd %xmm0, (\OB)(%rbp)
	.endm

	.section .rodata
	.align 16
ABSMASK:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
C1:	.double 1.0
C085:	.double 0.85
C010:	.double 0.10
C075:	.double 0.75
C050:	.double 0.50
C1E99:	.double 1e-99
C1E36:	.double 1e-36
C1312:	.double 1.0833333333333333
C025:	.double 0.25
C3:	.double 3.0
C5:	.double 5.0
C6:	.double 6.0
C7:	.double 7.0
C11:	.double 11.0
C01:	.double 0.1
C03:	.double 0.3
C05:	.double 0.5
C06:	.double 0.6

	.text
ni_faceflux:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $1024, %rsp

	mov %rdi, N(%rbp)
	mov %rdx, SHK(%rbp)
	mov %rcx, HYB(%rbp)
	mov %r8, FLUXP(%rbp)
	mov %rsi, %r14              # q
	movsd %xmm0, TINY(%rbp)
	movsd %xmm1, SMD(%rbp)
	movsd %xmm2, SMP(%rbp)
	movsd %xmm3, CVIS(%rbp)

	# temp storage: flat (m), left (7m), right (7m), m = n+2
	lea 2(%rdi), %rax
	mov %rax, M(%rbp)
	imul $120, %rax, %rdx
	sub %rdx, %rsp
	and $-16, %rsp
	mov %rsp, %r15
	mov %rax, %rcx
	shl $3, %rcx
	lea (%r15,%rcx), %rdx
	mov %rdx, LEFTB(%rbp)
	shl $3, %rcx
	lea (%r15,%rcx), %rdx
	mov %rdx, RIGHTB(%rbp)

	# ================= phase 1: flattening =================
	xor %ebx, %ebx
.L1_loop:
	imul $56, %rbx, %r13
	lea 112(%r14,%r13), %r13     # record of cell c=j-1
	movsd 88(%r13), %xmm0        # p(c+1)
	subsd -24(%r13), %xmm0       # - p(c-1)
	andpd ABSMASK(%rip), %xmm0   # d1
	movsd 144(%r13), %xmm1       # p(c+2)
	subsd -80(%r13), %xmm1       # - p(c-2)
	andpd ABSMASK(%rip), %xmm1   # d2
	movapd %xmm0, %xmm3          # keep d1
	maxsd C1E99(%rip), %xmm1     # max(d2,1e-99)
	divsd %xmm1, %xmm0           # b
	movsd 40(%r13), %xmm2        # gamma(c)
	mulsd 32(%r13), %xmm2        # gamma*p
	movapd %xmm3, %xmm4
	divsd %xmm2, %xmm4           # z
	movsd C085(%rip), %xmm5
	subsd %xmm0, %xmm5           # 0.85-b
	divsd C010(%rip), %xmm5
	minsd C1(%rip), %xmm5
	xorpd %xmm6, %xmm6
	maxsd %xmm6, %xmm5           # a
	movsd C1(%rip), %xmm7       # g = 1
	movsd 64(%r13), %xmm6        # u(c+1)
	comisd 8(%r13), %xmm6        # vs u(c)
	jae .L1_flat
	movsd C075(%rip), %xmm7
	subsd %xmm4, %xmm7           # 0.75-z
	divsd C050(%rip), %xmm7
	minsd C1(%rip), %xmm7
	maxsd %xmm5, %xmm7           # g = max(a, ...)
.L1_flat:
	minsd C1(%rip), %xmm7
	movsd %xmm7, (%r15,%rbx,8)   # flat[j]
	inc %rbx
	cmp M(%rbp), %rbx
	jl .L1_loop

	# ================= phase 2: face states =================
	xor %ebx, %ebx
.L2_j:
	xor %r12d, %r12d
.L2_k:
	imul $56, %rbx, %r13
	add %r14, %r13
	lea (%r13,%r12,8), %r13      # s0 = cell c-2, var k
	movsd (%r13), %xmm8          # s0
	movsd 56(%r13), %xmm9        # s1
	movsd 112(%r13), %xmm10      # s2
	movsd 168(%r13), %xmm11      # s3
	movsd 224(%r13), %xmm12      # s4

	# beta1
	movapd %xmm9, %xmm0
	addsd %xmm9, %xmm0
	movapd %xmm8, %xmm1
	subsd %xmm0, %xmm1
	addsd %xmm10, %xmm1
	mulsd %xmm1, %xmm1
	mulsd C1312(%rip), %xmm1
	movapd %xmm9, %xmm2
	addsd %xmm9, %xmm2
	addsd %xmm2, %xmm2
	movapd %xmm8, %xmm3
	subsd %xmm2, %xmm3
	movapd %xmm10, %xmm2
	mulsd C3(%rip), %xmm2
	addsd %xmm2, %xmm3
	mulsd %xmm3, %xmm3
	mulsd C025(%rip), %xmm3
	addsd %xmm3, %xmm1
	movsd %xmm1, SB1(%rbp)

	# beta2
	movapd %xmm10, %xmm0
	addsd %xmm10, %xmm0
	movapd %xmm9, %xmm1
	subsd %xmm0, %xmm1
	addsd %xmm11, %xmm1
	mulsd %xmm1, %xmm1
	mulsd C1312(%rip), %xmm1
	movapd %xmm9, %xmm3
	subsd %xmm11, %xmm3
	mulsd %xmm3, %xmm3
	mulsd C025(%rip), %xmm3
	addsd %xmm3, %xmm1
	movsd %xmm1, SB2(%rbp)

	# beta3
	movapd %xmm11, %xmm0
	addsd %xmm11, %xmm0
	movapd %xmm10, %xmm1
	subsd %xmm0, %xmm1
	addsd %xmm12, %xmm1
	mulsd %xmm1, %xmm1
	mulsd C1312(%rip), %xmm1
	movapd %xmm11, %xmm2
	addsd %xmm11, %xmm2
	addsd %xmm2, %xmm2
	movapd %xmm10, %xmm3
	mulsd C3(%rip), %xmm3
	subsd %xmm2, %xmm3
	addsd %xmm12, %xmm3
	mulsd %xmm3, %xmm3
	mulsd C025(%rip), %xmm3
	addsd %xmm3, %xmm1
	movsd %xmm1, SB3(%rbp)

	# tau = |b1 - b3|
	movsd SB1(%rbp), %xmm0
	subsd %xmm1, %xmm0
	andpd ABSMASK(%rip), %xmm0
	movsd %xmm0, SATAU(%rbp)

	# c1, c2, c3
	movsd SB1(%rbp), %xmm4
	addsd C1E36(%rip), %xmm4
	movsd SATAU(%rbp), %xmm5
	divsd %xmm4, %xmm5
	addsd C1(%rip), %xmm5
	movsd %xmm5, SC1(%rbp)
	movsd SB2(%rbp), %xmm4
	addsd C1E36(%rip), %xmm4
	movsd SATAU(%rbp), %xmm5
	divsd %xmm4, %xmm5
	addsd C1(%rip), %xmm5
	movsd %xmm5, SC2(%rbp)
	movsd SB3(%rbp), %xmm4
	addsd C1E36(%rip), %xmm4
	movsd SATAU(%rbp), %xmm5
	divsd %xmm4, %xmm5
	addsd C1(%rip), %xmm5
	movsd %xmm5, SC3(%rbp)

	# R1
	movapd %xmm8, %xmm0
	addsd %xmm8, %xmm0
	movapd %xmm9, %xmm1
	mulsd C7(%rip), %xmm1
	subsd %xmm1, %xmm0
	movapd %xmm10, %xmm1
	mulsd C11(%rip), %xmm1
	addsd %xmm1, %xmm0
	divsd C6(%rip), %xmm0
	movsd %xmm0, SR1(%rbp)

	# R2
	movapd %xmm10, %xmm0
	mulsd C5(%rip), %xmm0
	subsd %xmm9, %xmm0
	movapd %xmm11, %xmm1
	addsd %xmm11, %xmm1
	addsd %xmm1, %xmm0
	divsd C6(%rip), %xmm0
	movsd %xmm0, SR2(%rbp)

	# R3
	movapd %xmm10, %xmm0
	addsd %xmm10, %xmm0
	movapd %xmm11, %xmm1
	mulsd C5(%rip), %xmm1
	addsd %xmm1, %xmm0
	subsd %xmm12, %xmm0
	divsd C6(%rip), %xmm0
	movsd %xmm0, SR3(%rbp)

	# L1
	movapd %xmm9, %xmm0
	mulsd C5(%rip), %xmm0
	subsd %xmm8, %xmm0
	movapd %xmm10, %xmm1
	addsd %xmm10, %xmm1
	addsd %xmm1, %xmm0
	divsd C6(%rip), %xmm0
	movsd %xmm0, SL1(%rbp)

	# L2
	movapd %xmm9, %xmm0
	addsd %xmm9, %xmm0
	movapd %xmm10, %xmm1
	mulsd C5(%rip), %xmm1
	addsd %xmm1, %xmm0
	subsd %xmm11, %xmm0
	divsd C6(%rip), %xmm0
	movsd %xmm0, SL2(%rbp)

	# L3
	movapd %xmm10, %xmm0
	mulsd C11(%rip), %xmm0
	movapd %xmm11, %xmm1
	mulsd C7(%rip), %xmm1
	subsd %xmm1, %xmm0
	movapd %xmm12, %xmm1
	addsd %xmm12, %xmm1
	addsd %xmm1, %xmm0
	divsd C6(%rip), %xmm0
	movsd %xmm0, SL3(%rbp)

	# right reconstruction r (weights 0.1,0.6,0.3)
	movsd SC1(%rbp), %xmm0
	mulsd C01(%rip), %xmm0
	movsd SC2(%rbp), %xmm1
	mulsd C06(%rip), %xmm1
	movsd SC3(%rbp), %xmm2
	mulsd C03(%rip), %xmm2
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	divsd %xmm3, %xmm0
	divsd %xmm3, %xmm1
	divsd %xmm3, %xmm2
	mulsd SR1(%rbp), %xmm0
	mulsd SR2(%rbp), %xmm1
	mulsd SR3(%rbp), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	movsd %xmm0, SRR(%rbp)

	# left reconstruction l (weights 0.3,0.6,0.1)
	movsd SC1(%rbp), %xmm0
	mulsd C03(%rip), %xmm0
	movsd SC2(%rbp), %xmm1
	mulsd C06(%rip), %xmm1
	movsd SC3(%rbp), %xmm2
	mulsd C01(%rip), %xmm2
	movapd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm2, %xmm3
	divsd %xmm3, %xmm0
	divsd %xmm3, %xmm1
	divsd %xmm3, %xmm2
	mulsd SL1(%rbp), %xmm0
	mulsd SL2(%rbp), %xmm1
	mulsd SL3(%rbp), %xmm2
	addsd %xmm1, %xmm0
	addsd %xmm2, %xmm0
	movsd %xmm0, SLL(%rbp)

	# flattening blend
	movsd (%r15,%rbx,8), %xmm13      # f
	movsd C1(%rip), %xmm14
	subsd %xmm13, %xmm14             # 1-f
	movsd SLL(%rbp), %xmm0
	mulsd %xmm13, %xmm0
	movapd %xmm14, %xmm1
	mulsd %xmm10, %xmm1
	addsd %xmm1, %xmm0               # l
	movsd SRR(%rbp), %xmm2
	mulsd %xmm13, %xmm2
	movapd %xmm14, %xmm3
	mulsd %xmm10, %xmm3
	addsd %xmm3, %xmm2               # r

	# monotonicity check: if (r-s2)*(s2-l) <= 0 then l=r=s2
	movapd %xmm2, %xmm3
	subsd %xmm10, %xmm3
	movapd %xmm10, %xmm4
	subsd %xmm0, %xmm4
	mulsd %xmm4, %xmm3
	xorpd %xmm4, %xmm4
	comisd %xmm4, %xmm3
	ja .L2_mono_done
	jp .L2_mono_done
	movapd %xmm10, %xmm0
	movapd %xmm10, %xmm2
.L2_mono_done:
	# store LEFT[j][k] = l, RIGHT[j][k] = r
	mov %rbx, %rax
	shl $3, %rax
	sub %rbx, %rax
	add %r12, %rax                   # 7j+k
	mov LEFTB(%rbp), %rdx
	movsd %xmm0, (%rdx,%rax,8)
	mov RIGHTB(%rbp), %rdx
	movsd %xmm2, (%rdx,%rax,8)

	inc %r12
	cmp $7, %r12
	jl .L2_k

	# clamp rho (index 0) and p (index 4) of LEFT[j] and RIGHT[j]
	mov %rbx, %rax
	shl $3, %rax
	sub %rbx, %rax                   # 7j
	mov LEFTB(%rbp), %rdx
	movsd (%rdx,%rax,8), %xmm0
	maxsd SMD(%rbp), %xmm0
	movsd %xmm0, (%rdx,%rax,8)
	movsd 32(%rdx,%rax,8), %xmm0
	maxsd SMP(%rbp), %xmm0
	movsd %xmm0, 32(%rdx,%rax,8)
	mov RIGHTB(%rbp), %rdx
	movsd (%rdx,%rax,8), %xmm0
	maxsd SMD(%rbp), %xmm0
	movsd %xmm0, (%rdx,%rax,8)
	movsd 32(%rdx,%rax,8), %xmm0
	maxsd SMP(%rbp), %xmm0
	movsd %xmm0, 32(%rdx,%rax,8)

	inc %rbx
	cmp M(%rbp), %rbx
	jl .L2_j

	# ================= phase 3: fluxes =================
	xor %ebx, %ebx
.L3_loop:
	mov RIGHTB(%rbp), %r12
	imul $56, %rbx, %rax
	add %rax, %r12                   # LP = right[f]
	mov LEFTB(%rbp), %r13
	add %rax, %r13
	add $56, %r13                    # RP = left[f]

	# min(rho_L, rho_R, p_L, p_R) < tiny ?
	movsd 0(%r12), %xmm0
	minsd 0(%r13), %xmm0
	minsd 32(%r12), %xmm0
	minsd 32(%r13), %xmm0
	comisd TINY(%rbp), %xmm0
	jb .L3_zero

	# sound speeds
	movsd 40(%r12), %xmm0
	mulsd 32(%r12), %xmm0
	divsd 0(%r12), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, cL(%rbp)
	movsd 40(%r13), %xmm0
	mulsd 32(%r13), %xmm0
	divsd 0(%r13), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, cR(%rbp)

	# U_L, F_L, U_R, F_R
	BUILDUF %r12, -320, -400
	BUILDUF %r13, -360, -440

	# SL, SR
	movsd 8(%r12), %xmm0        # uL
	movapd %xmm0, %xmm1
	subsd cL(%rbp), %xmm1       # uL-cL
	addsd cL(%rbp), %xmm0       # uL+cL
	movsd 8(%r13), %xmm2        # uR
	movapd %xmm2, %xmm3
	subsd cR(%rbp), %xmm3       # uR-cR
	addsd cR(%rbp), %xmm2       # uR+cR
	minsd %xmm3, %xmm1
	maxsd %xmm2, %xmm0
	movsd %xmm1, SLs(%rbp)
	movsd %xmm0, SRs(%rbp)

	# hybrid with shock flag?
	cmpq $0, HYB(%rbp)
	je .L3_plain
	mov SHK(%rbp), %rax
	cmpq $0, (%rax,%rbx,8)
	jne .L3_hyb
	cmpq $0, 8(%rax,%rbx,8)
	jne .L3_hyb

.L3_plain:
	xorpd %xmm15, %xmm15
	movsd SLs(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jae .L3_copyL                # SL >= 0
	movsd SRs(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jb .L3_copyR                 # SR < 0

	# HLLC
	movsd SLs(%rbp), %xmm0
	subsd 8(%r12), %xmm0
	mulsd 0(%r12), %xmm0
	movsd %xmm0, lm(%rbp)
	movsd SRs(%rbp), %xmm0
	subsd 8(%r13), %xmm0
	mulsd 0(%r13), %xmm0
	movsd %xmm0, rm(%rbp)
	movsd rm(%rbp), %xmm0
	mulsd 8(%r13), %xmm0        # rm*uR
	movsd lm(%rbp), %xmm1
	mulsd 8(%r12), %xmm1        # lm*uL
	subsd %xmm1, %xmm0
	addsd 32(%r12), %xmm0       # + pL
	subsd 32(%r13), %xmm0       # - pR
	movsd rm(%rbp), %xmm1
	subsd lm(%rbp), %xmm1       # rm-lm
	divsd %xmm1, %xmm0
	movsd %xmm0, qs(%rbp)
	movsd qs(%rbp), %xmm0
	subsd 8(%r12), %xmm0        # qs-uL
	mulsd lm(%rbp), %xmm0
	addsd 32(%r12), %xmm0       # + pL
	movsd %xmm0, ps(%rbp)

	# choose K
	xorpd %xmm15, %xmm15
	movsd qs(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jae .L3_kL
	lea -360(%rbp), %r11        # U_R
	lea -440(%rbp), %r9         # F_R
	mov %r13, %r10
	movsd SRs(%rbp), %xmm13
	jmp .L3_kdone
.L3_kL:
	lea -320(%rbp), %r11        # U_L
	lea -400(%rbp), %r9         # F_L
	mov %r12, %r10
	movsd SLs(%rbp), %xmm13
.L3_kdone:
	movsd %xmm13, Sk(%rbp)

	# nk = S-u_K (xmm0), dk = S-qs (xmm1), tmp = rho_K*nk/dk (xmm2)
	movsd Sk(%rbp), %xmm0
	movapd %xmm0, %xmm1
	subsd 8(%r10), %xmm0
	subsd qs(%rbp), %xmm1
	movsd 0(%r10), %xmm2
	mulsd %xmm0, %xmm2
	divsd %xmm1, %xmm2
	movsd Sk(%rbp), %xmm13

	# component 0
	movapd %xmm2, %xmm3
	subsd 0(%r11), %xmm3
	mulsd %xmm13, %xmm3
	addsd 0(%r9), %xmm3
	movsd %xmm3, -480(%rbp)
	# component 1
	movapd %xmm2, %xmm3
	mulsd qs(%rbp), %xmm3
	subsd 8(%r11), %xmm3
	mulsd %xmm13, %xmm3
	addsd 8(%r9), %xmm3
	movsd %xmm3, -472(%rbp)
	# component 2
	movsd 16(%r11), %xmm3
	mulsd %xmm0, %xmm3
	divsd %xmm1, %xmm3
	subsd 16(%r11), %xmm3
	mulsd %xmm13, %xmm3
	addsd 16(%r9), %xmm3
	movsd %xmm3, -464(%rbp)
	# component 3
	movsd 24(%r11), %xmm3
	mulsd %xmm0, %xmm3
	divsd %xmm1, %xmm3
	subsd 24(%r11), %xmm3
	mulsd %xmm13, %xmm3
	addsd 24(%r9), %xmm3
	movsd %xmm3, -456(%rbp)
	# component 4
	movsd 32(%r11), %xmm3
	mulsd %xmm0, %xmm3          # U_K4*nk
	movsd ps(%rbp), %xmm4
	mulsd qs(%rbp), %xmm4       # ps*qs
	addsd %xmm4, %xmm3
	movsd 32(%r10), %xmm4       # p_K
	mulsd 8(%r10), %xmm4        # p_K*u_K
	subsd %xmm4, %xmm3
	divsd %xmm1, %xmm3
	subsd 32(%r11), %xmm3
	mulsd %xmm13, %xmm3
	addsd 32(%r9), %xmm3
	movsd %xmm3, -448(%rbp)
	jmp .L3_visc

.L3_hyb:
	xorpd %xmm15, %xmm15
	movsd SLs(%rbp), %xmm0
	comisd %xmm15, %xmm0
	ja .L3_copyL                 # SL > 0
	movsd SRs(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jb .L3_copyR                 # SR < 0
	movsd SLs(%rbp), %xmm13
	movsd SRs(%rbp), %xmm14
	movapd %xmm14, %xmm15
	mulsd %xmm13, %xmm15         # SR*SL
	movapd %xmm14, %xmm12
	subsd %xmm13, %xmm12         # SR-SL
	HYBV -400, -440, -320, -360, -480
	HYBV -392, -432, -312, -352, -472
	HYBV -384, -424, -304, -344, -464
	HYBV -376, -416, -296, -336, -456
	HYBV -368, -408, -288, -328, -448
	jmp .L3_visc

.L3_copyL:
	COPY5 -400, -480
	jmp .L3_visc
.L3_copyR:
	COPY5 -440, -480
	jmp .L3_visc

.L3_zero:
	xorpd %xmm0, %xmm0
	movsd %xmm0, -480(%rbp)
	movsd %xmm0, -472(%rbp)
	movsd %xmm0, -464(%rbp)
	movsd %xmm0, -456(%rbp)
	movsd %xmm0, -448(%rbp)

.L3_visc:
	movsd CVIS(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	je .L3_store
	imul $56, %rbx, %rsi
	lea 112(%r14,%rsi), %rsi     # A = cell f-1
	lea 56(%rsi), %rdi           # B = cell f
	movsd 8(%rsi), %xmm0
	subsd 8(%rdi), %xmm0         # uA-uB
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd CVIS(%rbp), %xmm0
	movsd %xmm0, NU(%rbp)
	CBUILD %rsi, -600
	CBUILD %rdi, -640
	movsd -600(%rbp), %xmm0
	subsd -640(%rbp), %xmm0
	mulsd NU(%rbp), %xmm0
	addsd -480(%rbp), %xmm0
	movsd %xmm0, -480(%rbp)
	movsd -592(%rbp), %xmm0
	subsd -632(%rbp), %xmm0
	mulsd NU(%rbp), %xmm0
	addsd -472(%rbp), %xmm0
	movsd %xmm0, -472(%rbp)
	movsd -584(%rbp), %xmm0
	subsd -624(%rbp), %xmm0
	mulsd NU(%rbp), %xmm0
	addsd -464(%rbp), %xmm0
	movsd %xmm0, -464(%rbp)
	movsd -576(%rbp), %xmm0
	subsd -616(%rbp), %xmm0
	mulsd NU(%rbp), %xmm0
	addsd -456(%rbp), %xmm0
	movsd %xmm0, -456(%rbp)
	movsd -568(%rbp), %xmm0
	subsd -608(%rbp), %xmm0
	mulsd NU(%rbp), %xmm0
	addsd -448(%rbp), %xmm0
	movsd %xmm0, -448(%rbp)

.L3_store:
	mov FLUXP(%rbp), %rax
	mov %rbx, %rdx
	imul $40, %rdx, %rdx
	add %rdx, %rax
	movsd -480(%rbp), %xmm0
	movsd %xmm0, 0(%rax)
	movsd -472(%rbp), %xmm0
	movsd %xmm0, 8(%rax)
	movsd -464(%rbp), %xmm0
	movsd %xmm0, 16(%rax)
	movsd -456(%rbp), %xmm0
	movsd %xmm0, 24(%rax)
	movsd -448(%rbp), %xmm0
	movsd %xmm0, 32(%rax)

	inc %rbx
	cmp N(%rbp), %rbx
	jle .L3_loop

	# epilogue
	lea -40(%rbp), %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size ni_faceflux, .-ni_faceflux
	.section .note.GNU-stack,"",@progbits
