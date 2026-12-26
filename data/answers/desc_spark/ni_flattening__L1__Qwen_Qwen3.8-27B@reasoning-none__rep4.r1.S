	.section .rodata
	.align 8
.Lmask_abs:
	.quad	0x7FFFFFFFFFFFFFFF
.Lconst_1:
	.quad	0x3FF0000000000000
.Lconst_0:
	.quad	0x0000000000000000
.Lconst_1e_99:
	.quad	0x231E02589A04390B
.Lconst_085:
	.quad	0x3FEB333333333333
.Lconst_010:
	.quad	0x3FC999999999999A
.Lconst_075:
	.quad	0x3FE8000000000000
.Lconst_050:
	.quad	0x3FE0000000000000

	.text
	.globl ni_flattening
	.type ni_flattening, @function

ni_flattening:
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r14
	mov	%rsi, %r12
	mov	%rdx, %r13

	mov	%r14, %rcx
	xor	%rax, %rax

loop_start:
	test	%rcx, %rcx
	jle	loop_end

	# Compute base offset: (i+2) * 7 * 8 = (i+2) * 56
	# We'll use %rax as i, and compute offsets
	# i+2
	mov	%rax, %r8
	add	$2, %r8
	# (i+2) * 56
	mov	%r8, %rbx
	imul	$56, %rbx
	# Now %rbx = (i+2)*56, which is the base offset for cell i+2
	# But we need to access cells i-2, i-1, i, i+1, i+2
	# Cell j is at offset 7*(j+2)*8 = (j+2)*56
	# So for cell j, offset = (j+2)*56

	# We need:
	# p[i-2], p[i-1], p[i], p[i+1], p[i+2]
	# gamma[i]
	# u[i], u[i+1]

	# Let's define a helper: offset for cell j = (j+2)*56
	# i is in %rax
	# i-2: (i-2+2)*56 = i*56
	# i-1: (i-1+2)*56 = (i+1)*56
	# i:   (i+2)*56
	# i+1: (i+1+2)*56 = (i+3)*56
	# i+2: (i+2+2)*56 = (i+4)*56

	# p[i-2]: offset = i*56, field 4 (pressure is index 4, so byte offset 4*8=32)
	# p[i-1]: offset = (i+1)*56, field 4
	# p[i]:   offset = (i+2)*56, field 4
	# p[i+1]: offset = (i+3)*56, field 4
	# p[i+2]: offset = (i+4)*56, field 4

	# gamma[i]: offset = (i+2)*56, field 5 (byte offset 5*8=40)
	# u[i]:     offset = (i+2)*56, field 1 (x-velocity, byte offset 1*8=8)
	# u[i+1]:   offset = (i+3)*56, field 1

	# Let's load the needed values

	# For i*56:
	mov	%rax, %rbx
	imul	$56, %rbx
	movsd	(%r12, %rbx, 1, 32), %xmm0      # p[i-2]

	# For (i+1)*56:
	lea	%rax, %rbx
	add	$1, %rbx
	imul	$56, %rbx
	movsd	(%r12, %rbx, 1, 32), %xmm1      # p[i-1]
	movsd	(%r12, %rbx, 1, 8), %xmm2       # u[i+1]

	# For (i+2)*56:
	lea	%rax, %rbx
	add	$2, %rbx
	imul	$56, %rbx
	movsd	(%r12, %rbx, 1, 32), %xmm3      # p[i]
	movsd	(%r12, %rbx, 1, 40), %xmm4      # gamma[i]
	movsd	(%r12, %rbx, 1, 8), %xmm5       # u[i]

	# For (i+3)*56:
	lea	%rax, %rbx
	add	$3, %rbx
	imul	$56, %rbx
	movsd	(%r12, %rbx, 1, 32), %xmm6      # p[i+1]

	# For (i+4)*56:
	lea	%rax, %rbx
	add	$4, %rbx
	imul	$56, %rbx
	movsd	(%r12, %rbx, 1, 32), %xmm7      # p[i+2]

	# d1 = |p[i+1] - p[i-1]|
	movsd	%xmm6, %xmm8
	subsd	%xmm1, %xmm8
	andpd	.Lmask_abs(%rip), %xmm8

	# d2 = |p[i+2] - p[i-2]|
	movsd	%xmm7, %xmm9
	subsd	%xmm0, %xmm9
	andpd	.Lmask_abs(%rip), %xmm9

	# b = d1 / max(d2, 1e-99)
	movsd	.Lconst_1e_99(%rip), %xmm10
	maxsd	%xmm10, %xmm9
	divsd	%xmm9, %xmm8
	movsd	%xmm8, %xmm10                  # save b in xmm10

	# z = d1 / (gamma[i] * p[i])
	movsd	%xmm4, %xmm11
	mulsd	%xmm3, %xmm11
	movsd	%xmm8, %xmm12                  # reload d1
	divsd	%xmm11, %xmm12
	movsd	%xmm12, %xmm13                 # save z in xmm13

	# a = max(0, min(1, (0.85 - b) / 0.10))
	movsd	.Lconst_085(%rip), %xmm14
	subsd	%xmm10, %xmm14
	movsd	.Lconst_010(%rip), %xmm15
	divsd	%xmm15, %xmm14
	movsd	.Lconst_1(%rip), %xmm0
	minsd	%xmm0, %xmm14
	movsd	.Lconst_0(%rip), %xmm1
	maxsd	%xmm1, %xmm14
	movsd	%xmm14, %xmm2                  # save a in xmm2

	# f = 1
	movsd	.Lconst_1(%rip), %xmm3

	# if u[i+1] < u[i]:
	comisd	%xmm5, %xmm2                   # compare u[i+1] and u[i]
	jae	.Lskip_if

	# f = max(a, min(1, (0.75 - z) / 0.50))
	movsd	.Lconst_075(%rip), %xmm4
	subsd	%xmm13, %xmm4
	movsd	.Lconst_050(%rip), %xmm5
	divsd	%xmm5, %xmm4
	movsd	.Lconst_1(%rip), %xmm6
	minsd	%xmm6, %xmm4
	maxsd	%xmm2, %xmm4
	movsd	%xmm4, %xmm3

.Lskip_if:
	# flat[i] = min(1, f)
	movsd	.Lconst_1(%rip), %xmm4
	minsd	%xmm4, %xmm3
	movsd	%xmm3, (%r13, %rax, 8)

	inc	%rax
	dec	%rcx
	jmp	loop_start

loop_end:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	ret

	.size ni_flattening, .-ni_flattening
