.section .rodata
.align 32
abs_mask:
	.quad 0x7FFFFFFFFFFFFFFF
	.quad 0x7FFFFFFFFFFFFFFF
	.quad 0x7FFFFFFFFFFFFFFF
	.quad 0x7FFFFFFFFFFFFFFF

inc4_0:
	.quad 0
	.quad 56
	.quad 112
	.quad 168

inc4_1:
	.quad 224
	.quad 280
	.quad 336
	.quad 392

const_1e99:
	.double 1e-99
	.double 1e-99
	.double 1e-99
	.double 1e-99

const_10:
	.double 10.0
	.double 10.0
	.double 10.0
	.double 10.0

const_8_5:
	.double 8.5
	.double 8.5
	.double 8.5
	.double 8.5

const_0:
	.double 0.0
	.double 0.0
	.double 0.0
	.double 0.0

const_1:
	.double 1.0
	.double 1.0
	.double 1.0
	.double 1.0

const_2:
	.double 2.0
	.double 2.0
	.double 2.0
	.double 2.0

const_1_5:
	.double 1.5
	.double 1.5
	.double 1.5
	.double 1.5

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function

.macro compute_val j0_reg val_dest
	# j0_reg: GP register holding j0 (64-bit)
	# val_dest: YMM register to receive the 4 results
	# Uses temporaries: %ymm0-%ymm11, %ymm12 (inc4_0), %ymm13 (inc4_1), %ymm11 (abs_mask)
	# Uses GP: %r9, %r10, %r11 for base offsets

	# base_pressure = 56*(j0-2) + 200
	mov %r9, \j0_reg
	sub %r9, 2
	imul %r9, %r9, 56
	add %r9, 200

	# base_vx = 56*(j0-1) + 176
	mov %r10, \j0_reg
	sub %r10, 1
	imul %r10, %r10, 56
	add %r10, 176

	# base_gamma = 56*j0 + 208
	mov %r11, \j0_reg
	imul %r11, %r11, 56
	add %r11, 208

	# Gather pressures first 4
	vpbroadcastq %ymm0, %r9
	vpaddq %ymm0, %ymm0, %ymm12
	vgatherdpd (%rsi, %ymm0, 1), %ymm4

	# Gather pressures next 4
	vpbroadcastq %ymm0, %r9
	vpaddq %ymm0, %ymm0, %ymm13
	vgatherdpd (%rsi, %ymm0, 1), %ymm5

	# Gather vx first 4
	vpbroadcastq %ymm0, %r10
	vpaddq %ymm0, %ymm0, %ymm12
	vgatherdpd (%rsi, %ymm0, 1), %ymm6

	# Gather vx next 4
	vpbroadcastq %ymm0, %r10
	vpaddq %ymm0, %ymm0, %ymm13
	vgatherdpd (%rsi, %ymm0, 1), %ymm7

	# Gather gamma (4)
	vpbroadcastq %ymm0, %r11
	vpaddq %ymm0, %ymm0, %ymm12
	vgatherdpd (%rsi, %ymm0, 1), %ymm8

	# %ymm4 = p_c0..c3, %ymm5 = p_c4..c7
	# %ymm6 = vx_v0..v3, %ymm7 = vx_v4..v7
	# %ymm8 = gamma_j0..j3

	# Pressure shuffles
	valignq $1, %ymm4, %ymm5, %ymm2    # p_jm1
	valignq $2, %ymm4, %ymm5, %ymm3    # p_j
	valignq $3, %ymm4, %ymm5, %ymm9    # p_jp1
	# %ymm4 = p_jm2, %ymm5 = p_jp2

	# vx shuffles
	valignq $2, %ymm6, %ymm7, %ymm7    # vx_jp1 = v2,v3,v4,v5
	# %ymm6 = vx_jm1

	# d = |p_jp1 - p_jm1|
	vsubpd %ymm9, %ymm2, %ymm0
	vandpd %ymm11, %ymm0, %ymm0

	# d2 = |p_jp2 - p_jm2|
	vsubpd %ymm5, %ymm4, %ymm1
	vandpd %ymm11, %ymm1, %ymm1

	# max(d2, 1e-99)
	vmaxpd const_1e99(%rip), %ymm1, %ymm1

	# beta = d / max_d2
	vdivpd %ymm1, %ymm0, %ymm0

	# z = d / (gamma_j * p_j)
	vmulpd %ymm8, %ymm3, %ymm1
	vdivpd %ymm1, %ymm0, %ymm1

	# A = 8.5 - 10*beta
	vmulpd const_10(%rip), %ymm0, %ymm2
	vsubpd %ymm2, const_8_5(%rip), %ymm2

	# clamp A to [0,1]
	vmaxpd const_0(%rip), %ymm2, %ymm2
	vminpd const_1(%rip), %ymm2, %ymm2

	# B = 1.5 - 2*z
	vmulpd const_2(%rip), %ymm1, %ymm3
	vsubpd %ymm3, const_1_5(%rip), %ymm3

	# cap B at 1
	vminpd const_1(%rip), %ymm3, %ymm3

	# cond = (vx_jp1 < vx_jm1)
	vcmppd $1, %ymm7, %ymm6, %ymm4

	# max(A,B)
	vmaxpd %ymm3, %ymm2, %ymm5

	# blend: val = cond ? max(A,B) : 1.0
	vandpd %ymm4, %ymm5, %ymm10
	vandnpd %ymm4, const_1(%rip), %ymm11
	vorpd %ymm11, %ymm10, %ymm10
	vmovapd %ymm10, \val_dest
.endm

spark_flattening:
	# Load constants into YMM registers
	vmovdqa abs_mask(%rip), %ymm11
	vmovdqa inc4_0(%rip), %ymm12
	vmovdqa inc4_1(%rip), %ymm13

	# %rdi = n, %rsi = q, %rdx = flat
	mov %rcx, 0
	mov %rax, %rdi
	sub %rax, 4
	jl .Lscalar_init

.Lvec_loop:
	# First block: j0 = rcx - 1
	mov %r8, %rcx
	sub %r8, 1
	compute_val %r8, %ymm14

	# Second block: j0 = rcx + 1
	mov %r8, %rcx
	add %r8, 1
	compute_val %r8, %ymm15

	# %ymm14 = [val[I-1], val[I], val[I+1], val[I+2]]
	# %ymm15 = [val[I+1], val[I+2], val[I+3], val[I+4]]
	# Build Y = [val[I], val[I+1], val[I+2], val[I+3]]
	vextractf128 $0, %ymm14, %xmm0
	vextractf128 $1, %ymm14, %xmm1
	vextractf128 $1, %ymm15, %xmm2

	vshufpd $1, %xmm0, %xmm1, %xmm3
	vshufpd $1, %xmm1, %xmm2, %xmm4

	vmovapd %xmm3, %ymm0
	vinsertf128 $1, %xmm4, %ymm0, %ymm0

	vminpd %ymm14, %ymm0, %ymm1
	vminpd %ymm1, %ymm15, %ymm2

	vmovupd %ymm2, (%rdx, %rcx, 8)

	add %rcx, 4
	cmp %rcx, %rax
	jle .Lvec_loop

.Lscalar_init:
	mov %rcx, 0

.Lscalar_loop:
	cmp %rcx, %rdi
	jge .Ldone

	vzeroupper

	# min_val = 1.0
	movsd const_1(%rip), %xmm0

	mov %r8, %rcx
	sub %r8, 1
	mov %r9, 3

.Lscalar_j_loop:
	# j in %r8
	mov %rax, %r8
	imul %rax, %rax, 56
	add %rax, 168

	movsd 32(%rsi, %rax), %xmm1    # p_j
	movsd 40(%rsi, %rax), %xmm2    # gamma_j
	movsd 8(%rsi, %rax), %xmm3     # vx_j

	# j-2
	mov %rbx, %r8
	sub %rbx, 2
	imul %rbx, %rbx, 56
	add %rbx, 168
	movsd 32(%rsi, %rbx), %xmm4    # p_{j-2}

	# j-1
	mov %rbx, %r8
	sub %rbx, 1
	imul %rbx, %rbx, 56
	add %rbx, 168
	movsd 32(%rsi, %rbx), %xmm5    # p_{j-1}
	movsd 8(%rsi, %rbx), %xmm6     # vx_{j-1}

	# j+1
	mov %rbx, %r8
	add %rbx, 1
	imul %rbx, %rbx, 56
	add %rbx, 168
	movsd 32(%rsi, %rbx), %xmm7    # p_{j+1}
	movsd 8(%rsi, %rbx), %xmm8     # vx_{j+1}

	# j+2
	mov %rbx, %r8
	add %rbx, 2
	imul %rbx, %rbx, 56
	add %rbx, 168
	movsd 32(%rsi, %rbx), %xmm9    # p_{j+2}

	# d = |p_{j+1} - p_{j-1}|
	movsd %xmm7, %xmm10
	subsd %xmm5, %xmm10
	andpd abs_mask(%rip), %xmm10

	# d2 = |p_{j+2} - p_{j-2}|
	movsd %xmm9, %xmm11
	subsd %xmm4, %xmm11
	andpd abs_mask(%rip), %xmm11

	# max(d2, 1e-99)
	maxsd const_1e99(%rip), %xmm11

	# beta = d / max_d2
	divsd %xmm11, %xmm10

	# z = d / (gamma_j * p_j)
	mulsd %xmm1, %xmm2
	movsd %xmm10, %xmm11
	divsd %xmm2, %xmm11

	# A = 8.5 - 10*beta
	mulsd const_10(%rip), %xmm10
	movsd const_8_5(%rip), %xmm12
	subsd %xmm10, %xmm12

	# clamp A
	maxsd const_0(%rip), %xmm12
	minsd const_1(%rip), %xmm12

	# B = 1.5 - 2*z
	mulsd const_2(%rip), %xmm11
	movsd const_1_5(%rip), %xmm13
	subsd %xmm11, %xmm13

	# cap B
	minsd const_1(%rip), %xmm13

	# cond = (vx_{j+1} < vx_{j-1})
	ucomisd %xmm8, %xmm6
	jb .Lcond_true

	movsd const_1(%rip), %xmm14
	jmp .Lcond_done

.Lcond_true:
	maxsd %xmm13, %xmm12
	movsd %xmm12, %xmm14

.Lcond_done:
	minsd %xmm14, %xmm0

	add %r8, 1
	dec %r9
	jnz .Lscalar_j_loop

	movsd %xmm0, (%rdx, %rcx, 8)

	inc %rcx
	jmp .Lscalar_loop

.Ldone:
	ret

.size spark_flattening, .-spark_flattening
