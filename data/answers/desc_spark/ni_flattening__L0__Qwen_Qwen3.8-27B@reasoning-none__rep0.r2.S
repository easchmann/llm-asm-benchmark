	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

ni_flattening:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	movq	%rsp, %rbp

	# rdi = n
	# rsi = q
	# rdx = flat
	movq	%rdi, %r13    # r13 = n
	movq	%rsi, %rbx    # rbx = q
	movq	%rdx, %r12    # r12 = flat

	movq	$0, %r14     # r14 = i

.Lloop:
	cmpq	%r13, %r14
	jge	.Lend

	# Compute base offset for cell i: base = (i + 2) * 7 * 8 = (i+2) * 56
	movq	%r14, %r15
	addq	$2, %r15
	imulq	$56, %r15    # r15 = (i+2)*56

	# Load Q(i-2, PRES) and Q(i+2, PRES)
	# Q(i-2, PRES) is at offset: (i-2+2)*56 + 4*8 = i*56 + 32
	# Wait, let me recompute offsets relative to rbx (q base)
	# Q(k, v) = q[7*(k+2) + v]
	# offset = (7*(k+2) + v) * 8

	# For cell (i-2): offset = (7*((i-2)+2) + 4) * 8 = (7*i + 4)*8 = 56*i + 32
	# For cell (i-1): offset = (7*((i-1)+2) + 4) * 8 = (7*(i+1) + 4)*8 = (7*i + 11)*8 = 56*i + 88
	# For cell (i):   offset = (7*(i+2) + v)*8 = (7*i + 14 + v)*8 = 56*i + 112 + 8*v
	# For cell (i+1): offset = (7*((i+1)+2) + v)*8 = (7*(i+3) + v)*8 = (7*i + 21 + v)*8 = 56*i + 168 + 8*v
	# For cell (i+2): offset = (7*((i+2)+2) + v)*8 = (7*(i+4) + v)*8 = (7*i + 28 + v)*8 = 56*i + 224 + 8*v

	# So:
	# Q(i-2, PRES=4): 56*i + 32
	# Q(i-1, PRES=4): 56*i + 88
	# Q(i, DENS=0):   56*i + 112
	# Q(i, VELX=1):   56*i + 120
	# Q(i, VELY=2):   56*i + 128
	# Q(i, VELZ=3):   56*i + 136
	# Q(i, PRES=4):   56*i + 144
	# Q(i, GAMC=5):   56*i + 152
	# Q(i, RHOE=6):   56*i + 160
	# Q(i+1, VELX=1): 56*i + 168 + 8 = 56*i + 176
	# Q(i+1, PRES=4): 56*i + 168 + 32 = 56*i + 200
	# Q(i+2, PRES=4): 56*i + 224 + 32 = 56*i + 256

	# Let's use r15 = i (not (i+2)*56), and compute offsets from there.
	# Actually, let me restructure: use r15 = i, and compute offsets as 56*i + const

	movq	%r14, %r15
	imulq	$56, %r15    # r15 = i * 56

	# Q(i-2, PRES) = q[56*i + 32]
	movsd	32(%rbx, %r15), %xmm0     # Q(i-2, PRES)

	# Q(i+2, PRES) = q[56*i + 256]
	movsd	256(%rbx, %r15), %xmm1    # Q(i+2, PRES)

	# dp2 = Q(i+2, PRES) - Q(i-2, PRES)
	subsd	%xmm0, %xmm1

	# |dp2|
	movsd	%xmm1, %xmm2
	andpd	.Lmask_neg, %xmm2

	# Q(i-1, PRES) = q[56*i + 88]
	movsd	88(%rbx, %r15), %xmm3     # Q(i-1, PRES)

	# Q(i+1, PRES) = q[56*i + 200]
	movsd	200(%rbx, %r15), %xmm4    # Q(i+1, PRES)

	# dp = Q(i+1, PRES) - Q(i-1, PRES)
	subsd	%xmm3, %xmm4

	# |dp|
	movsd	%xmm4, %xmm5
	andpd	.Lmask_neg, %xmm5

	# b = |dp| / (|dp2| > 1e-99 ? |dp2| : 1e-99)
	movsd	.Lone_e_99, %xmm6
	comisd	%xmm6, %xmm2
	jbe	.Luse_small

	movsd	%xmm2, %xmm7
.Luse_dp2:
	# b = |dp| / |dp2|
	divsd	%xmm7, %xmm5
	jmp	.Lb_done

.Luse_small:
	movsd	.Lone_e_99, %xmm7
	divsd	%xmm7, %xmm5

.Lb_done:
	# xmm5 = b

	# z = |dp| / (Q(i, GAMC) * Q(i, PRES))
	# Q(i, GAMC) = q[56*i + 152]
	movsd	152(%rbx, %r15), %xmm6    # Q(i, GAMC)

	# Q(i, PRES) = q[56*i + 144]
	movsd	144(%rbx, %r15), %xmm7    # Q(i, PRES)

	mulsd	%xmm7, %xmm6              # gamma * pres

	# Reload |dp| (xmm5 was modified? No, xmm5 = b now. Let's reload)
	# Actually, |dp| was in xmm5 before we divided. Let me recompute or save it.
	# I'll recompute |dp| for z.
	movsd	200(%rbx, %r15), %xmm8    # Q(i+1, PRES)
	subsd	%xmm3, %xmm8              # dp (signed)
	andpd	.Lmask_neg, %xmm8         # |dp|

	divsd	%xmm6, %xmm8              # xmm8 = z

	# a = (0.85 - b) / 0.10
	movsd	.Lzero_p_85, %xmm9
	subsd	%xmm5, %xmm9               # 0.85 - b
	movsd	.Lzero_p_10, %xmm10
	divsd	%xmm10, %xmm9              # a = (0.85 - b) / 0.10

	# a = a < 1.0 ? a : 1.0  (i.e., min(a, 1.0))
	movsd	.Lone, %xmm11
	comisd	%xmm11, %xmm9
	jnl	.La_clamp_high               # if a >= 1.0, clamp to 1.0
	jmp	.La_high_done
.La_clamp_high:
	movsd	%xmm11, %xmm9
.La_high_done:

	# a = a > 0.0 ? a : 0.0  (i.e., max(a, 0.0))
	movsd	.Lzero, %xmm11
	comisd	%xmm11, %xmm9
	jle	.La_clamp_low                # if a <= 0.0, clamp to 0.0
	jmp	.La_low_done
.La_clamp_low:
	movsd	%xmm11, %xmm9
.La_low_done:

	# xmm9 = a (clamped to [0, 1])

	# f = 1.0
	movsd	.Lone, %xmm10

	# if (Q(i+1, VELX) < Q(i, VELX))
	# Q(i+1, VELX) = q[56*i + 176]
	movsd	176(%rbx, %r15), %xmm11    # Q(i+1, VELX)

	# Q(i, VELX) = q[56*i + 120]
	movsd	120(%rbx, %r15), %xmm12    # Q(i, VELX)

	comisd	%xmm12, %xmm11
	jnl	.Lf_done                       # if Q(i+1, VELX) >= Q(i, VELX), skip

	# fz = (0.75 - z) / 0.50
	movsd	.Lzero_p_75, %xmm13
	subsd	%xmm8, %xmm13               # 0.75 - z
	movsd	.Lzero_p_50, %xmm14
	divsd	%xmm14, %xmm13              # fz

	# fz = fz < 1.0 ? fz : 1.0  (i.e., min(fz, 1.0))
	movsd	.Lone, %xmm15
	comisd	%xmm15, %xmm13
	jnl	.Lfz_clamp_high
	jmp	.Lfz_high_done
.Lfz_clamp_high:
	movsd	%xmm15, %xmm13
.Lfz_high_done:

	# f = a > fz ? a : fz  (i.e., max(a, fz))
	comisd	%xmm13, %xmm9
	jle	.Lf_use_fz                    # if a <= fz, use fz
	jmp	.Lf_use_a
.Lf_use_fz:
	movsd	%xmm13, %xmm10
	jmp	.Lf_done
.Lf_use_a:
	movsd	%xmm9, %xmm10

.Lf_done:
	# flat[i] = f < 1.0 ? f : 1.0  (i.e., min(f, 1.0))
	comisd	.Lone, %xmm10
	jnl	.Lflat_clamp
	jmp	.Lflat_done
.Lflat_clamp:
	movsd	.Lone, %xmm10
.Lflat_done:

	# Store to flat[i]
	movq	%r14, %r15
	shlq	$3, %r15
	movsd	%xmm10, (%r12, %r15)

	# i++
	addq	$1, %r14
	jmp	.Lloop

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.align 8
.Lmask_neg:
	.quad	0x7FFFFFFFFFFFFFFF
	.align 8
.Lone_e_99:
	.double	1e-99
	.align 8
.Lzero_p_85:
	.double	0.85
	.align 8
.Lzero_p_10:
	.double	0.10
	.align 8
.Lone:
	.double	1.0
	.align 8
.Lzero:
	.double	0.0
	.align 8
.Lzero_p_75:
	.double	0.75
	.align 8
.Lzero_p_50:
	.double	0.50
	.previous

	.size	ni_flattening, .-ni_flattening
