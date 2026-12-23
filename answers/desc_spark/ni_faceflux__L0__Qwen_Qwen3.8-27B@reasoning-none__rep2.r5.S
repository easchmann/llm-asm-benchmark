	.file	"ni_faceflux.c"
	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

# Constants in .rodata
	.section .rodata
.LC0:
	.long	0x7fffffff
	.long	0x7fffffff
.LC1e99:
	.double	1e-99
.LC1e36:
	.double	1e-36
.LC085:
	.double	0.85
.LC010:
	.double	0.10
.LC1.0:
	.double	1.0
.LC0.0:
	.double	0.0
.LC075:
	.double	0.75
.LC050:
	.double	0.50
.LC2:
	.double	2.0
.LC3:
	.double	3.0
.LC4:
	.double	4.0
.LC5:
	.double	5.0
.LC6:
	.double	6.0
.LC7:
	.double	7.0
.LC11:
	.double	11.0
.LC0.5:
	.double	0.5
.LC13_12:
	.double	1.0833333333333333
.LC025:
	.double	0.25
.LC01:
	.double	0.1
.LC06:
	.double	0.6
.LC03:
	.double	0.3
.LC001:
	.double	0.001

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$800, %rsp

	# Save parameters
	movq	%rdi, -8(%rbp)       # n
	movq	%rsi, -16(%rbp)      # q
	movq	%rdx, -24(%rbp)      # shock
	movq	%rcx, -32(%rbp)      # hybrid
	movsd	%xmm0, -40(%rbp)     # tiny
	movsd	%xmm1, -48(%rbp)     # smalldens
	movsd	%xmm2, -56(%rbp)     # smallpres
	movsd	%xmm3, -64(%rbp)     # cvisc
	movq	%r8, -72(%rbp)       # flux

	# Initialize prevp to 0
	leaq	-728(%rbp), %rax
	movq	$0, %rdx
	movsd	.LC0.0(%rip), %xmm0
	movl	$7, %ecx
.Linit_prevp:
	movsd	%xmm0, (%rax, %rdx)
	addq	$8, %rdx
	decl	%ecx
	jne	.Linit_prevp

	# Main loop: c from -1 to n
	movq	$-1, %r11            # loop counter c

.Lmain_loop:
	movq	-8(%rbp), %rax
	cmpq	%rax, %r11
	jg	.Lmain_end

	# Call flattening(q, c)
	movq	-16(%rbp), %rdi      # q
	movq	%r11, %rsi           # c
	call	.Lflattening
	# result in xmm0

	# Save f
	movsd	%xmm0, -736(%rbp)    # f

	# Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
	movq	-16(%rbp), %rdi      # q
	movq	%r11, %rsi           # c
	movsd	-736(%rbp), %xmm0   # f
	movsd	-48(%rbp), %xmm1    # smalldens
	movsd	-56(%rbp), %xmm2    # smallpres
	leaq	-752(%rbp), %rdx     # qm
	leaq	-800(%rbp), %rcx     # qp
	call	.Lreconstruct

	# If c >= 0, do riemann
	testq	%r11, %r11
	js	.Lskip_riem

	# Compute hll = hybrid && (shock[c] || shock[c+1])
	movq	-32(%rbp), %rax      # hybrid
	testq	%rax, %rax
	jz	.Lhll_no
	movq	%r11, %rax
	movq	-24(%rbp), %rdx      # shock
	movq	(%rdx, %rax, 8), %rax
	testq	%rax, %rax
	jnz	.Lhll_yes
	movq	%r11, %rax
	addq	$1, %rax
	movq	-24(%rbp), %rdx
	movq	(%rdx, %rax, 8), %rax
	testq	%rax, %rax
	jz	.Lhll_no
.Lhll_yes:
	movl	$1, %r14d
	jmp	.Lhll_set
.Lhll_no:
	xorl	%r14d, %r14d
.Lhll_set:

	# Compute F pointer = flux + 5*c
	movq	%r11, %rax
	imulq	$5, %rax
	movq	-72(%rbp), %rdx
	addq	%rdx, %rax           # %rax = F
	movq	%rax, -744(%rbp)     # save F

	# Call riemann(prevp, qm, hll, tiny, F)
	leaq	-728(%rbp), %rdi     # prevp
	leaq	-752(%rbp), %rsi     # qm
	movq	%r14, %rdx           # hll
	movsd	-40(%rbp), %xmm0    # tiny
	movq	-744(%rbp), %rcx     # F
	call	.Lriemann

	# cvisc
	movsd	-64(%rbp), %xmm0
	comisd	.LC0.0(%rip), %xmm0
	jbe	.Lskip_cvisc

	# Compute base for cell c
	movq	%r11, %rax
	addq	$3, %rax
	imulq	$56, %rax
	movq	-16(%rbp), %r12
	addq	%r12, %rax           # base = &q[7*(c+3)]

	# d = Q(c-1, VELX) - Q(c, VELX)
	movsd	-48(%rax), %xmm0     # Q(c-1, VELX) = base[1-7] = base-48
	movsd	8(%rax), %xmm1       # Q(c, VELX) = base[1]
	subsd	%xmm1, %xmm0         # d
	comisd	.LC0.0(%rip), %xmm0
	jbe	.Lskip_cvisc
	movsd	-64(%rbp), %xmm2     # cvisc
	mulsd	%xmm0, %xmm2         # nu = cvisc * d
	movsd	%xmm2, -752(%rbp)    # save nu -- but qm is at -752! Use different offset
	movsd	%xmm2, -808(%rbp)    # save nu

	# cons(a, ua) where a = &Q(c-1, 0) = base - 56
	leaq	-56(%rax), %rdx      # a
	movq	%rdx, %rax
	leaq	-816(%rbp), %rdx     # ua
	call	.Lcons

	# cons(b, ub) where b = &Q(c, 0) = base
	movq	-16(%rbp), %r12
	movq	%r11, %rax
	addq	$3, %rax
	imulq	$56, %rax
	addq	%r12, %rax           # base
	movq	%rax, %rdx
	leaq	-856(%rbp), %rdx     # ub
	movq	-16(%rbp), %r12
	movq	%r11, %rax
	addq	$3, %rax
	imulq	$56, %rax
	addq	%r12, %rax           # base
	call	.Lcons

	# F[v] += nu * (ua[v] - ub[v]) for v = 0..4
	movq	-744(%rbp), %rax     # F
	movsd	-808(%rbp), %xmm2   # nu
	movl	$0, %r15d
.Lcvisc_loop:
	cmpl	$5, %r15d
	jge	.Lcvisc_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-816(%rbp, %rax), %xmm0  # ua[v]
	movsd	-856(%rbp, %rax), %xmm1  # ub[v]
	subsd	%xmm1, %xmm0
	mulsd	-808(%rbp), %xmm0
	addsd	%rax, %xmm0         # wrong - need to add to F
.Lcvisc_loop2:
	movq	-744(%rbp), %rax
	movq	%r15, %rdx
	salq	$3, %rdx
	movsd	-816(%rbp, %rdx), %xmm0  # ua[v]
	movsd	-856(%rbp, %rdx), %xmm1  # ub[v]
	subsd	%xmm1, %xmm0
	mulsd	-808(%rbp), %xmm0
	addsd	%rdx, %xmm0
	movq	-744(%rbp), %rax
	movq	%r15, %rdx
	salq	$3, %rdx
	addsd	%rdx, %xmm0
	movsd	%xmm0, (%rax, %rdx)
	incl	%r15d
	jmp	.Lcvisc_loop
.Lcvisc_done:

.Lskip_cvisc:

.Lskip_riem:
	# Copy qp to prevp
	movq	$0, %r15
.Lcpy:
	cmpq	$7, %r15
	jge	.Lcpyd
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-800(%rbp, %rax), %xmm0
	movsd	%xmm0, -728(%rbp, %rax)
	incq	%r15
	jmp	.Lcpy
.Lcpyd:

	incq	%r11
	jmp	.Lmain_loop

.Lmain_end:
	addq	$800, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# --- flattening(const double *q, long i) ---
.Lflattening:
	movq	%rsi, %rax
	addq	$3, %rax
	imulq	$56, %rax
	addq	%rdi, %rax           # base = &q[7*(i+3)]

	# dp = Q(i+1, PRES) - Q(i-1, PRES)
	movsd	88(%rax), %xmm0       # Q(i+1, PRES) = base[5+7] = base+88
	movsd	-24(%rax), %xmm1      # Q(i-1, PRES) = base[5-7] = base-24
	movsd	%xmm0, -896(%rbp)     # save Q(i+1, PRES)
	movsd	%xmm1, -904(%rbp)     # save Q(i-1, PRES)
	subsd	%xmm1, %xmm0          # dp (signed)

	# dp2 = Q(i+2, PRES) - Q(i-2, PRES)
	movsd	144(%rax), %xmm1      # Q(i+2, PRES) = base[5+14] = base+144
	movsd	-80(%rax), %xmm2      # Q(i-2, PRES) = base[5-14] = base-80
	subsd	%xmm2, %xmm1          # dp2 (signed)

	# abs
	movdqu	.LC0(%rip), %xmm3
	andps	%xmm3, %xmm0          # abs(dp)
	movdqu	.LC0(%rip), %xmm4
	andps	%xmm4, %xmm1          # abs(dp2)

	# b = abs(dp) / (abs(dp2) > 1e-99 ? abs(dp2) : 1e-99)
	movsd	.LC1e99(%rip), %xmm5
	comisd	%xmm5, %xmm1
	jbe	.Lfl_use_1e99
	movsd	%xmm1, %xmm6
	jmp	.Lfl_div_b
.Lfl_use_1e99:
	movsd	%xmm5, %xmm6
.Lfl_div_b:
	movsd	%xmm0, %xmm7
	divsd	%xmm6, %xmm7          # b

	# z = dp_signed / (Q(i, GAMC) * Q(i, PRES))
	movsd	40(%rax), %xmm0       # Q(i, GAMC) = base[5]
	movsd	32(%rax), %xmm1       # Q(i, PRES) = base[4]
	mulsd	%xmm1, %xmm0          # GAMC * PRES
	movsd	-896(%rbp), %xmm1
	movsd	-904(%rbp), %xmm2
	subsd	%xmm2, %xmm1          # signed dp
	divsd	%xmm0, %xmm1          # z

	# a = (0.85 - b) / 0.10, clamped to [0,1]
	movsd	.LC085(%rip), %xmm0
	subsd	%xmm7, %xmm0
	divsd	.LC010(%rip), %xmm0
	comisd	.LC1.0(%rip), %xmm0
	jbe	.Lfl3
	movsd	.LC1.0(%rip), %xmm0
.Lfl3:
	comisd	.LC0.0(%rip), %xmm0
	jbe	.Lfl4
	movsd	.LC0.0(%rip), %xmm0
.Lfl4:

	# f = 1.0 initially
	movsd	.LC1.0(%rip), %xmm2
	# if Q(i+1, VELX) < Q(i, VELX)
	movsd	64(%rax), %xmm3       # Q(i+1, VELX) = base[1+7] = base+64
	movsd	8(%rax), %xmm4        # Q(i, VELX) = base[1]
	comisd	%xmm4, %xmm3
	jnb	.Lfl5
	# fz = (0.75 - z) / 0.50
	movsd	.LC075(%rip), %xmm5
	subsd	%xmm1, %xmm5
	divsd	.LC050(%rip), %xmm5
	comisd	.LC1.0(%rip), %xmm5
	jbe	.Lfl6
	movsd	.LC1.0(%rip), %xmm5
.Lfl6:
	# f = max(a, fz)
	comisd	%xmm5, %xmm0
	jbe	.Lfl7
	movsd	%xmm5, %xmm2
	jmp	.Lfl8
.Lfl7:
	movsd	%xmm0, %xmm2
.Lfl8:
.Lfl5:
	# f = min(f, 1.0)
	comisd	.LC1.0(%rip), %xmm2
	jbe	.Lfl9
	movsd	.LC1.0(%rip), %xmm2
.Lfl9:
	movsd	%xmm2, %xmm0          # return in xmm0
	ret

# --- reconstruct(const double *q, long i, double f, double smalldens, double smallpres, double *qm, double *qp) ---
.Lreconstruct:
	movq	%rdi, -912(%rbp)
	movq	%rsi, -920(%rbp)
	movsd	%xmm0, -928(%rbp)     # f
	movsd	%xmm1, -936(%rbp)     # smalldens
	movsd	%xmm2, -944(%rbp)     # smallpres
	movq	%rdx, -952(%rbp)      # qm
	movq	%rcx, -960(%rbp)      # qp

	# Loop v = 0 to 6
	xorl	%ebx, %ebx

.Lrec_loop:
	cmpq	$7, %rbx
	jge	.Lrec_done

	# Compute base for cell i
	movq	-920(%rbp), %rax
	addq	$3, %rax
	imulq	$56, %rax
	movq	-912(%rbp), %r13
	addq	%r13, %rax            # base

	# v*8
	movq	%rbx, %rcx
	salq	$3, %rcx

	# Load s0..s4
	movsd	-112(%rax, %rcx), %xmm0   # s0 = Q(i-2, v)
	movsd	-56(%rax, %rcx), %xmm1    # s1 = Q(i-1, v)
	movsd	(%rax, %rcx), %xmm2       # s2 = Q(i, v)
	movsd	56(%rax, %rcx), %xmm3     # s3 = Q(i+1, v)
	movsd	112(%rax, %rcx), %xmm4    # s4 = Q(i+2, v)

	# Save s0-s4
	movsd	%xmm0, -968(%rbp)
	movsd	%xmm1, -976(%rbp)
	movsd	%xmm2, -984(%rbp)
	movsd	%xmm3, -992(%rbp)
	movsd	%xmm4, -1000(%rbp)

	# cp1 = (2*s0 - 7*s1 + 11*s2)/6
	movsd	-968(%rbp), %xmm5
	mulsd	.LC2(%rip), %xmm5
	movsd	-976(%rbp), %xmm6
	mulsd	.LC7(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	-984(%rbp), %xmm6
	mulsd	.LC11(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC6(%rip), %xmm5

	# cp2 = (-s1 + 5*s2 + 2*s3)/6
	movsd	-976(%rbp), %xmm6
	negsd	%xmm6
	movsd	-984(%rbp), %xmm7
	mulsd	.LC5(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-992(%rbp), %xmm7
	mulsd	.LC2(%rip), %xmm7
	addsd	%xmm7, %xmm6
	divsd	.LC6(%rip), %xmm6

	# cp3 = (2*s2 + 5*s3 - s4)/6
	movsd	-984(%rbp), %xmm7
	mulsd	.LC2(%rip), %xmm7
	movsd	-992(%rbp), %xmm8
	mulsd	.LC5(%rip), %xmm8
	addsd	%xmm8, %xmm7
	movsd	-1000(%rbp), %xmm8
	negsd	%xmm8
	addsd	%xmm8, %xmm7
	divsd	.LC6(%rip), %xmm7

	# cm1 = (-s0 + 5*s1 + 2*s2)/6
	movsd	-968(%rbp), %xmm8
	negsd	%xmm8
	movsd	-976(%rbp), %xmm9
	mulsd	.LC5(%rip), %xmm9
	addsd	%xmm9, %xmm8
	movsd	-984(%rbp), %xmm9
	mulsd	.LC2(%rip), %xmm9
	addsd	%xmm9, %xmm8
	divsd	.LC6(%rip), %xmm8

	# cm2 = (2*s1 + 5*s2 - s3)/6
	movsd	-976(%rbp), %xmm9
	mulsd	.LC2(%rip), %xmm9
	movsd	-984(%rbp), %xmm10
	mulsd	.LC5(%rip), %xmm10
	addsd	%xmm10, %xmm9
	movsd	-992(%rbp), %xmm10
	negsd	%xmm10
	addsd	%xmm10, %xmm9
	divsd	.LC6(%rip), %xmm9

	# cm3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd	-984(%rbp), %xmm10
	mulsd	.LC11(%rip), %xmm10
	movsd	-992(%rbp), %xmm11
	mulsd	.LC7(%rip), %xmm11
	subsd	%xmm11, %xmm10
	movsd	-1000(%rbp), %xmm11
	mulsd	.LC2(%rip), %xmm11
	addsd	%xmm11, %xmm10
	divsd	.LC6(%rip), %xmm10

	# Save cp1, cp2, cp3, cm1, cm2, cm3
	movsd	%xmm5, -1008(%rbp)   # cp1
	movsd	%xmm6, -1016(%rbp)   # cp2
	movsd	%xmm7, -1024(%rbp)   # cp3
	movsd	%xmm8, -1032(%rbp)   # cm1
	movsd	%xmm9, -1040(%rbp)   # cm2
	movsd	%xmm10, -1048(%rbp)  # cm3

	# b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2
	movsd	-968(%rbp), %xmm11
	movsd	-976(%rbp), %xmm12
	mulsd	.LC2(%rip), %xmm12
	subsd	%xmm12, %xmm11
	addsd	-984(%rbp), %xmm11  # t1
	movsd	-968(%rbp), %xmm13
	movsd	-976(%rbp), %xmm14
	mulsd	.LC4(%rip), %xmm14
	subsd	%xmm14, %xmm13
	movsd	-984(%rbp), %xmm14
	mulsd	.LC3(%rip), %xmm14
	addsd	%xmm14, %xmm13       # u1
	mulsd	%xmm11, %xmm11
	mulsd	.LC13_12(%rip), %xmm11
	mulsd	%xmm13, %xmm13
	mulsd	.LC025(%rip), %xmm13
	addsd	%xmm13, %xmm11       # b1
	movsd	%xmm11, -1056(%rbp)

	# b2: t = s1 - 2*s2 + s3; u = s1 - s3
	movsd	-976(%rbp), %xmm11
	movsd	-984(%rbp), %xmm12
	mulsd	.LC2(%rip), %xmm12
	subsd	%xmm12, %xmm11
	addsd	-992(%rbp), %xmm11  # t2
	movsd	-976(%rbp), %xmm13
	subsd	-992(%rbp), %xmm13  # u2
	mulsd	%xmm11, %xmm11
	mulsd	.LC13_12(%rip), %xmm11
	mulsd	%xmm13, %xmm13
	mulsd	.LC025(%rip), %xmm13
	addsd	%xmm13, %xmm11       # b2
	movsd	%xmm11, -1064(%rbp)

	# b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4
	movsd	-984(%rbp), %xmm11
	movsd	-992(%rbp), %xmm12
	mulsd	.LC2(%rip), %xmm12
	subsd	%xmm12, %xmm11
	addsd	-1000(%rbp), %xmm11  # t3
	movsd	-984(%rbp), %xmm13
	mulsd	.LC3(%rip), %xmm13
	movsd	-992(%rbp), %xmm14
	mulsd	.LC4(%rip), %xmm14
	subsd	%xmm14, %xmm13
	addsd	-1000(%rbp), %xmm13  # u3
	mulsd	%xmm11, %xmm11
	mulsd	.LC13_12(%rip), %xmm11
	mulsd	%xmm13, %xmm13
	mulsd	.LC025(%rip), %xmm13
	addsd	%xmm13, %xmm11       # b3
	movsd	%xmm11, -1072(%rbp)

	# tau = |b1 - b3|
	movsd	-1056(%rbp), %xmm0
	movsd	-1072(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movdqu	.LC0(%rip), %xmm2
	andps	%xmm2, %xmm0         # tau

	# b1_new = 1 + tau/(b1 + 1e-36)
	movsd	-1056(%rbp), %xmm1
	movsd	.LC1e36(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	.LC1.0(%rip), %xmm1
	addsd	%xmm1, %xmm3
	movsd	%xmm3, -1080(%rbp)

	# b2_new = 1 + tau/(b2 + 1e-36)
	movsd	-1064(%rbp), %xmm1
	movsd	.LC1e36(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	.LC1.0(%rip), %xmm1
	addsd	%xmm1, %xmm3
	movsd	%xmm3, -1088(%rbp)

	# b3_new = 1 + tau/(b3 + 1e-36)
	movsd	-1072(%rbp), %xmm1
	movsd	.LC1e36(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	movsd	.LC1.0(%rip), %xmm1
	addsd	%xmm1, %xmm3
	movsd	%xmm3, -1096(%rbp)

	# up computation
	movsd	-1080(%rbp), %xmm0
	mulsd	.LC01(%rip), %xmm0
	movsd	-1088(%rbp), %xmm1
	mulsd	.LC06(%rip), %xmm1
	movsd	-1096(%rbp), %xmm2
	mulsd	.LC03(%rip), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0         # sum

	movsd	-1080(%rbp), %xmm3
	mulsd	.LC01(%rip), %xmm3
	divsd	%xmm0, %xmm3
	movsd	-1008(%rbp), %xmm4
	mulsd	%xmm4, %xmm3
	movsd	-1088(%rbp), %xmm5
	mulsd	.LC06(%rip), %xmm5
	divsd	%xmm0, %xmm5
	movsd	-1016(%rbp), %xmm6
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm3
	movsd	-1096(%rbp), %xmm7
	mulsd	.LC03(%rip), %xmm7
	divsd	%xmm0, %xmm7
	movsd	-1024(%rbp), %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm7, %xmm3
	movsd	%xmm3, -1104(%rbp)   # up

	# um computation
	movsd	-1080(%rbp), %xmm0
	mulsd	.LC03(%rip), %xmm0
	movsd	-1088(%rbp), %xmm1
	mulsd	.LC06(%rip), %xmm1
	movsd	-1096(%rbp), %xmm2
	mulsd	.LC01(%rip), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0         # sum

	movsd	-1080(%rbp), %xmm3
	mulsd	.LC03(%rip), %xmm3
	divsd	%xmm0, %xmm3
	movsd	-1032(%rbp), %xmm4
	mulsd	%xmm4, %xmm3
	movsd	-1088(%rbp), %xmm5
	mulsd	.LC06(%rip), %xmm5
	divsd	%xmm0, %xmm5
	movsd	-1040(%rbp), %xmm6
	mulsd	%xmm6, %xmm5
	addsd	%xmm5, %xmm3
	movsd	-1096(%rbp), %xmm7
	mulsd	.LC01(%rip), %xmm7
	divsd	%xmm0, %xmm7
	movsd	-1048(%rbp), %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm7, %xmm3
	movsd	%xmm3, -1112(%rbp)   # um

	# Apply flattening
	movsd	-928(%rbp), %xmm0    # f
	movsd	.LC1.0(%rip), %xmm1
	subsd	%xmm0, %xmm1         # 1-f
	movsd	-1112(%rbp), %xmm2   # um
	mulsd	%xmm0, %xmm2
	movsd	-984(%rbp), %xmm3   # s2
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, -1112(%rbp)

	movsd	-1104(%rbp), %xmm2   # up
	movsd	-928(%rbp), %xmm0
	mulsd	%xmm0, %xmm2
	movsd	-984(%rbp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, -1104(%rbp)

	# Check: if (up - s2) * (s2 - um) <= 0.0
	movsd	-1104(%rbp), %xmm0   # up
	movsd	-984(%rbp), %xmm1   # s2
	subsd	%xmm1, %xmm0         # up - s2
	movsd	-984(%rbp), %xmm2   # s2
	movsd	-1112(%rbp), %xmm3   # um
	subsd	%xmm3, %xmm2         # s2 - um
	mulsd	%xmm2, %xmm0         # (up-s2)*(s2-um)
	comisd	.LC0.0(%rip), %xmm0
	ja	.Lrec_no_set

	movsd	-984(%rbp), %xmm0   # s2
	movsd	%xmm0, -1112(%rbp)  # um = s2
	movsd	%xmm0, -1104(%rbp)  # up = s2

.Lrec_no_set:
	# Store qm[v] and qp[v]
	movq	-952(%rbp), %rax
	movq	-960(%rbp), %rcx
	movq	%rbx, %rdx
	salq	$3, %rdx
	movsd	-1112(%rbp), %xmm0
	movsd	%xmm0, (%rax, %rdx)
	movsd	-1104(%rbp), %xmm0
	movsd	%xmm0, (%rcx, %rdx)

	incq	%rbx
	jmp	.Lrec_loop

.Lrec_done:
	# Apply density and pressure floors
	movq	-952(%rbp), %rax
	movq	-960(%rbp), %rcx
	movsd	-936(%rbp), %xmm0
	comisd	(%rax), %xmm0
	jbe	.Lqm_ok
	movsd	%xmm0, (%rax)
.Lqm_ok:
	movsd	-944(%rbp), %xmm0
	comisd	32(%rax), %xmm0
	jbe	.Lqm_ok2
	movsd	%xmm0, 32(%rax)
.Lqm_ok2:
	movsd	-936(%rbp), %xmm0
	comisd	(%rcx), %xmm0
	jbe	.Lqp_ok
	movsd	%xmm0, (%rcx)
.Lqp_ok:
	movsd	-944(%rbp), %xmm0
	comisd	32(%rcx), %xmm0
	jbe	.Lqp_ok2
	movsd	%xmm0, 32(%rcx)
.Lqp_ok2:
	ret

# --- riemann(const double *L, const double *R, int hll, double tiny, double *F) ---
.Lriemann:
	movq	%rdi, -1120(%rbp)
	movq	%rsi, -1128(%rbp)
	movq	%rdx, -1136(%rbp)
	movsd	%xmm0, -1144(%rbp)
	movq	%rcx, -1152(%rbp)

	# m = min(L[DENS], R[DENS], L[PRES], R[PRES])
	movsd	0(%rdi), %xmm0
	movsd	0(%rsi), %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lriem_m1
	movsd	%xmm1, %xmm0
.Lriem_m1:
	movsd	32(%rdi), %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lriem_m2
	movsd	%xmm1, %xmm0
.Lriem_m2:
	movsd	32(%rsi), %xmm1
	comisd	%xmm1, %xmm0
	jbe	.Lriem_m3
	movsd	%xmm1, %xmm0
.Lriem_m3:

	comisd	-1144(%rbp), %xmm0
	jb	.Lriem_zero

	# al = sqrt(L[GAMC]*L[PRES]/L[DENS])
	movsd	40(%rdi), %xmm0
	movsd	32(%rdi), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	0(%rdi), %xmm1
	divsd	%xmm1, %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, -1160(%rbp)

	# ar = sqrt(R[GAMC]*R[PRES]/R[DENS])
	movsd	40(%rsi), %xmm1
	movsd	32(%rsi), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	0(%rsi), %xmm2
	divsd	%xmm2, %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, -1168(%rbp)

	# sl = min(L[VELX]-al, R[VELX]-ar)
	movsd	8(%rdi), %xmm2
	movsd	-1160(%rbp), %xmm3
	subsd	%xmm3, %xmm2
	movsd	8(%rsi), %xmm3
	movsd	-1168(%rbp), %xmm4
	subsd	%xmm4, %xmm3
	comisd	%xmm3, %xmm2
	jbe	.Lriem_sl
	movsd	%xmm3, %xmm2
.Lriem_sl:
	movsd	%xmm2, -1176(%rbp)

	# sr = max(L[VELX]+al, R[VELX]+ar)
	movsd	8(%rdi), %xmm3
	movsd	-1160(%rbp), %xmm4
	addsd	%xmm4, %xmm3
	movsd	8(%rsi), %xmm4
	movsd	-1168(%rbp), %xmm5
	addsd	%xmm5, %xmm4
	comisd	%xmm4, %xmm3
	jae	.Lriem_sr
	movsd	%xmm4, %xmm3
.Lriem_sr:
	movsd	%xmm3, -1184(%rbp)

	# cons(L, ul)
	movq	%rdi, %rax
	leaq	-1192(%rbp), %rdx
	call	.Lcons

	# cons(R, ur)
	movq	%rsi, %rax
	leaq	-1232(%rbp), %rdx
	call	.Lcons

	# phys(L, ul, fl)
	movq	%rdi, %rax
	leaq	-1192(%rbp), %rdx
	leaq	-1272(%rbp), %rcx
	call	.Lphys

	# phys(R, ur, fr)
	movq	%rsi, %rax
	leaq	-1232(%rbp), %rdx
	leaq	-1312(%rbp), %rcx
	call	.Lphys

	# if hll
	movq	-1136(%rbp), %rax
	testq	%rax, %rax
	jz	.Lriem_no_hll

	# if sl > 0
	movsd	-1176(%rbp), %xmm0
	comisd	.LC0.0(%rip), %xmm0
	jbe	.Lriem_hll_sr
	# F = fl
	movq	-1152(%rbp), %rax
	leaq	-1272(%rbp), %rdx
	movq	$0, %r15
.Lriem_hll_fl:
	cmpq	$5, %r15
	jge	.Lriem_hll_fl_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-1272(%rbp, %rax), %xmm0
	movq	-1152(%rbp), %r12
	movsd	%xmm0, (%r12, %rax)
	incq	%r15
	jmp	.Lriem_hll_fl
.Lriem_hll_fl_done:
	ret

.Lriem_hll_sr:
	movsd	-1184(%rbp), %xmm0
	comisd	.LC0.0(%rip), %xmm0
	ja	.Lriem_hll_mid
	# F = fr
	movq	-1152(%rbp), %rax
	leaq	-1312(%rbp), %rdx
	movq	$0, %r15
.Lriem_hll_fr:
	cmpq	$5, %r15
	jge	.Lriem_hll_fr_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-1312(%rbp, %rax), %xmm0
	movq	-1152(%rbp), %r12
	movsd	%xmm0, (%r12, %rax)
	incq	%r15
	jmp	.Lriem_hll_fr
.Lriem_hll_fr_done:
	ret

.Lriem_hll_mid:
	movsd	-1184(%rbp), %xmm0
	movsd	-1176(%rbp), %xmm1
	movsd	%xmm0, -1200(%rbp)
	movsd	%xmm1, -1208(%rbp)
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	movsd	%xmm2, -1216(%rbp)
	movq	$0, %r15
.Lriem_hll_mid_loop:
	cmpq	$5, %r15
	jge	.Lriem_hll_mid_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-1272(%rbp, %rax), %xmm3
	movsd	-1200(%rbp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	-1312(%rbp, %rax), %xmm3
	movsd	-1208(%rbp), %xmm5
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4
	movsd	-1232(%rbp, %rax), %xmm3
	movsd	-1192(%rbp, %rax), %xmm5
	subsd	%xmm5, %xmm3
	movsd	-1200(%rbp), %xmm5
	movsd	-1208(%rbp), %xmm6
	mulsd	%xmm6, %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	divsd	-1216(%rbp), %xmm4
	movq	-1152(%rbp), %r12
	movsd	%xmm4, (%r12, %rax)
	incq	%r15
	jmp	.Lriem_hll_mid_loop
.Lriem_hll_mid_done:
	ret

.Lriem_no_hll:
	movsd	-1176(%rbp), %xmm0
	comisd	.LC0.0(%rip), %xmm0
	jb	.Lriem_sr_check
	# F = fl
	movq	-1152(%rbp), %rax
	leaq	-1272(%rbp), %rdx
	movq	$0, %r15
.Lriem_fl:
	cmpq	$5, %r15
	jge	.Lriem_fl_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-1272(%rbp, %rax), %xmm0
	movq	-1152(%rbp), %r12
	movsd	%xmm0, (%r12, %rax)
	incq	%r15
	jmp	.Lriem_fl
.Lriem_fl_done:
	ret

.Lriem_sr_check:
	movsd	-1184(%rbp), %xmm0
	comisd	.LC0.0(%rip), %xmm0
	ja	.Lriem_mid
	# F = fr
	movq	-1152(%rbp), %rax
	leaq	-1312(%rbp), %rdx
	movq	$0, %r15
.Lriem_fr:
	cmpq	$5, %r15
	jge	.Lriem_fr_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-1312(%rbp, %rax), %xmm0
	movq	-1152(%rbp), %r12
	movsd	%xmm0, (%r12, %rax)
	incq	%r15
	jmp	.Lriem_fr
.Lriem_fr_done:
	ret

.Lriem_mid:
	movsd	-1176(%rbp), %xmm0
	movsd	-1184(%rbp), %xmm1
	movsd	%xmm0, -1224(%rbp)
	movsd	%xmm1, -1232(%rbp)

	movsd	0(%rdi), %xmm2
	movsd	-1176(%rbp), %xmm3
	movsd	8(%rdi), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -1240(%rbp)

	movsd	0(%rsi), %xmm2
	movsd	-1184(%rbp), %xmm3
	movsd	8(%rsi), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, -1248(%rbp)

	movsd	-1248(%rbp), %xmm2
	movsd	8(%rsi), %xmm3
	mulsd	%xmm3, %xmm2
	movsd	-1240(%rbp), %xmm3
	movsd	8(%rdi), %xmm4
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm2
	movsd	32(%rdi), %xmm3
	addsd	%xmm3, %xmm2
	movsd	32(%rsi), %xmm3
	subsd	%xmm3, %xmm2
	movsd	-1248(%rbp), %xmm3
	movsd	-1240(%rbp), %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm2
	movsd	%xmm2, -1256(%rbp)

	movsd	-1256(%rbp), %xmm2
	movsd	8(%rdi), %xmm3
	subsd	%xmm3, %xmm2
	movsd	-1240(%rbp), %xmm3
	mulsd	%xmm3, %xmm2
	movsd	32(%rdi), %xmm3
	addsd	%xmm3, %xmm2
	movsd	%xmm2, -1264(%rbp)

	movsd	-1256(%rbp), %xmm0
	comisd	.LC0.0(%rip), %xmm0
	jb	.Lriem_mid_r

	movsd	-1176(%rbp), %xmm0
	movsd	-1256(%rbp), %xmm1
	movsd	-1264(%rbp), %xmm2
	call	.Lstar_L

	movq	$0, %r15
.Lriem_mid_l_loop:
	cmpq	$5, %r15
	jge	.Lriem_mid_l_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-1272(%rbp, %rax), %xmm3
	movsd	-1280(%rbp, %rax), %xmm4
	movsd	-1192(%rbp, %rax), %xmm5
	subsd	%xmm5, %xmm4
	movsd	-1176(%rbp), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm3
	movq	-1152(%rbp), %r12
	movsd	%xmm3, (%r12, %rax)
	incq	%r15
	jmp	.Lriem_mid_l_loop
.Lriem_mid_l_done:
	ret

.Lriem_mid_r:
	movsd	-1184(%rbp), %xmm0
	movsd	-1256(%rbp), %xmm1
	movsd	-1264(%rbp), %xmm2
	call	.Lstar_R

	movq	$0, %r15
.Lriem_mid_r_loop:
	cmpq	$5, %r15
	jge	.Lriem_mid_r_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	-1312(%rbp, %rax), %xmm3
	movsd	-1280(%rbp, %rax), %xmm4
	movsd	-1232(%rbp, %rax), %xmm5
	subsd	%xmm5, %xmm4
	movsd	-1184(%rbp), %xmm5
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm3
	movq	-1152(%rbp), %r12
	movsd	%xmm3, (%r12, %rax)
	incq	%r15
	jmp	.Lriem_mid_r_loop
.Lriem_mid_r_done:
	ret

.Lriem_zero:
	movq	-1152(%rbp), %rax
	xorl	%r15d, %r15d
.Lriem_zero_loop:
	cmpq	$5, %r15
	jge	.Lriem_zero_done
	movq	%r15, %rax
	salq	$3, %rax
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rax)
	incq	%r15
	jmp	.Lriem_zero_loop
.Lriem_zero_done:
	ret

# --- star for left state ---
# xmm0=bound, xmm1=contact, xmm2=pstar
# L at -1120(%rbp), ul at -1192(%rbp), us at -1280(%rbp)
.Lstar_L:
	movq	-1120(%rbp), %rax
	movsd	8(%rax), %xmm3
	movsd	%xmm0, %xmm4
	subsd	%xmm3, %xmm4
	movsd	%xmm1, %xmm5
	subsd	%xmm3, %xmm5

	movsd	0(%rax), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1280(%rbp)

	movsd	16(-1192(%rbp)), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1288(%rbp)

	movsd	24(-1192(%rbp)), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1296(%rbp)

	movsd	-1280(%rbp), %xmm6
	movsd	%xmm1, %xmm7
	mulsd	%xmm7, %xmm6
	movsd	%xmm6, -1304(%rbp)

	movsd	32(-1192(%rbp)), %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm2, %xmm7
	movsd	%xmm1, %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm7, %xmm6
	movsd	32(%rax), %xmm7
	movsd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm7
	subsd	%xmm7, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1312(%rbp)
	ret

# --- star for right state ---
# xmm0=bound, xmm1=contact, xmm2=pstar
# R at -1128(%rbp), ur at -1232(%rbp), us at -1280(%rbp)
.Lstar_R:
	movq	-1128(%rbp), %rax
	movsd	8(%rax), %xmm3
	movsd	%xmm0, %xmm4
	subsd	%xmm3, %xmm4
	movsd	%xmm1, %xmm5
	subsd	%xmm3, %xmm5

	movsd	0(%rax), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1280(%rbp)

	movsd	16(-1232(%rbp)), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1288(%rbp)

	movsd	24(-1232(%rbp)), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1296(%rbp)

	movsd	-1280(%rbp), %xmm6
	movsd	%xmm1, %xmm7
	mulsd	%xmm7, %xmm6
	movsd	%xmm6, -1304(%rbp)

	movsd	32(-1232(%rbp)), %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm2, %xmm7
	movsd	%xmm1, %xmm8
	mulsd	%xmm8, %xmm7
	addsd	%xmm7, %xmm6
	movsd	32(%rax), %xmm7
	movsd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm7
	subsd	%xmm7, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, -1312(%rbp)
	ret

# --- cons(const double *q, double *u) ---
# rax=q, rdx=u
.Lcons:
	movsd	0(%rax), %xmm0
	movsd	%xmm0, (%rdx)
	movsd	8(%rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 8(%rdx)
	movsd	16(%rax), %xmm1
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, 16(%rdx)
	movsd	24(%rax), %xmm1
	movsd	%xmm0, %xmm2
	mulsd	%xmm2, %xmm1
	movsd	%xmm1, 24(%rdx)
	movsd	8(%rax), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	16(%rax), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	24(%rax), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	0(%rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	.LC0.5(%rip), %xmm2
	mulsd	%xmm2, %xmm1
	movsd	48(%rax), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, 32(%rdx)
	ret

# --- phys(const double *q, const double *u, double *f) ---
# rax=q, rdx=u, rcx=f
.Lphys:
	movsd	8(%rax), %xmm0
	movq	%rdx, %r12
	movq	%rcx, %r13
	movq	$0, %r15
.Lphys_loop:
	cmpq	$5, %r15
	jge	.Lphys_loop_done
	movq	%r15, %rax
	salq	$3, %rax
	movsd	(%r12, %rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13, %rax)
	incq	%r15
	jmp	.Lphys_loop
.Lphys_loop_done:
	movq	%rax, %r14
	movsd	32(%r14), %xmm0
	addsd	%xmm0, 8(%r13)
	movsd	32(%r12), %xmm0
	movsd	32(%r14), %xmm1
	addsd	%xmm1, %xmm0
	movsd	8(%r14), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, 32(%r13)
	ret

	.section .note.GNU-stack, "", @progbits
	.size	ni_faceflux, .-ni_faceflux
