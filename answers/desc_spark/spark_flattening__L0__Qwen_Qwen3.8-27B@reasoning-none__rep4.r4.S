	.text
	.globl spark_flattening
	.type spark_flattening, @function
	.align 16
spark_flattening:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	lea	rsp, %rbp

	# rdi = n, rsi = q, rdx = flat
	mov	%rsi, %r12		# r12 = q
	mov	%rdx, %r13		# r13 = flat
	mov	%rdi, %r14		# r14 = n

	test	%r14, %r14
	jle	.Ldone

	mov	$0, %rdi		# i = 0

.Louter_loop:
	# i is in rdi
	movsd	.LC1.0(%rip), %xmm9		# m = 1.0

	# Inner loop: ii = i-1 to i+1
	mov	%rdi, %rax
	sub	$1, %rax		# rax = ii = i - 1
	mov	$3, %rbx		# rbx = 3 iterations

.Linner_loop:
	# rax = ii
	# Compute base = q + 7*(ii+3)
	lea	3(%rax), %r15		# r15 = ii + 3
	imul	$7, %r15, %r15		# r15 = 7*(ii+3)
	add	%r12, %r15		# r15 = base pointer to cell ii

	# Offsets for cell ii:
	# DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
	# Q(ii, v) is at r15 + v*8
	# Q(ii-1, v) is at r15 - 7*8 + v*8 = r15 - 56 + v*8
	# Q(ii+1, v) is at r15 + 7*8 + v*8 = r15 + 56 + v*8
	# Q(ii-2, v) is at r15 - 14*8 + v*8 = r15 - 112 + v*8
	# Q(ii+2, v) is at r15 + 14*8 + v*8 = r15 + 112 + v*8

	# Load needed values
	# PRES = 4, GAMC = 5, VELX = 1

	# Q(ii-2, PRES) = r15 - 112 + 32 = r15 - 80
	movsd	-80(%r15), %xmm10		# Q(ii-2, PRES)
	# Q(ii-1, PRES) = r15 - 56 + 32 = r15 - 24
	movsd	-24(%r15), %xmm11		# Q(ii-1, PRES)
	# Q(ii, PRES) = r15 + 32
	movsd	32(%r15), %xmm12		# Q(ii, PRES)
	# Q(ii+1, PRES) = r15 + 56 + 32 = r15 + 88
	movsd	88(%r15), %xmm13		# Q(ii+1, PRES)
	# Q(ii+2, PRES) = r15 + 112 + 32 = r15 + 144
	movsd	144(%r15), %xmm14		# Q(ii+2, PRES)
	# Q(ii, GAMC) = r15 + 40
	movsd	40(%r15), %xmm15		# Q(ii, GAMC)
	# Q(ii-1, VELX) = r15 - 56 + 8 = r15 - 48
	movsd	-48(%r15), %xmm16		# Q(ii-1, VELX)
	# Q(ii+1, VELX) = r15 + 56 + 8 = r15 + 64
	movsd	64(%r15), %xmm17		# Q(ii+1, VELX)

	# dp = Q(ii+1, PRES) - Q(ii-1, PRES)
	movapd	%xmm13, %xmm18
	subsd	%xmm11, %xmm18		# xmm18 = dp

	# dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
	movapd	%xmm14, %xmm19
	subsd	%xmm10, %xmm19		# xmm19 = dp2

	# ad = |dp|
	movapd	%xmm18, %xmm20
	andpd	.LCsignmask(%rip), %xmm20		# xmm20 = ad

	# ad2 = |dp2|
	movapd	%xmm19, %xmm21
	andpd	.LCsignmask(%rip), %xmm21		# xmm21 = ad2

	# max_ad2 = (ad2 > 1e-99) ? ad2 : 1e-99
	movsd	.LC1e99(%rip), %xmm28
	comisd	%xmm28, %xmm21
	jbe	.Luse_1e99
	movapd	%xmm21, %xmm28		# use ad2
	jmp	.Lafter_max_ad2
.Luse_1e99:
	# xmm28 already holds 1e-99
.Lafter_max_ad2:
	# beta = ad / max_ad2
	movapd	%xmm20, %xmm22
	divsd	%xmm28, %xmm22		# xmm22 = beta

	# z = ad / (GAMC * PRES)
	movapd	%xmm15, %xmm23
	mulsd	%xmm12, %xmm23		# xmm23 = GAMC * PRES
	movapd	%xmm20, %xmm24
	divsd	%xmm23, %xmm24		# xmm24 = z

	# f = (0.85 - beta) / 0.10
	movsd	.LC085(%rip), %xmm25
	subsd	%xmm22, %xmm25		# xmm25 = 0.85 - beta
	movsd	.LC010(%rip), %xmm29
	divsd	%xmm29, %xmm25		# xmm25 = f = (0.85 - beta) / 0.10

	# Clamp f to [0, 1]
	movsd	.LC1.0(%rip), %xmm30
	comisd	%xmm30, %xmm25
	jge	.Lf_clamped1
	movapd	%xmm30, %xmm25
.Lf_clamped1:
	movsd	.LC0.0(%rip), %xmm31
	comisd	%xmm31, %xmm25
	jle	.Lf_clamped2
	movapd	%xmm31, %xmm25
.Lf_clamped2:
	# xmm25 = f clamped to [0,1]

	# if Q(ii+1, VELX) < Q(ii-1, VELX):
	comisd	%xmm16, %xmm17
	jnb	.Lno_compress

	# fz = (0.75 - z) / 0.50
	movsd	.LC075(%rip), %xmm27
	subsd	%xmm24, %xmm27		# xmm27 = 0.75 - z
	movsd	.LC050(%rip), %xmm32
	divsd	%xmm32, %xmm27		# xmm27 = fz = (0.75 - z) / 0.50

	# Clamp fz to [0, 1]
	movsd	.LC1.0(%rip), %xmm33
	comisd	%xmm33, %xmm27
	jge	.Lfz_clamped1
	movapd	%xmm33, %xmm27
.Lfz_clamped1:
	movsd	.LC0.0(%rip), %xmm34
	comisd	%xmm34, %xmm27
	jle	.Lfz_clamped2
	movapd	%xmm34, %xmm27
.Lfz_clamped2:
	# xmm27 = fz clamped to [0,1]

	# f = min(f, fz)
	comisd	%xmm25, %xmm27
	jbe	.Lkeep_f
	movapd	%xmm27, %xmm25
.Lkeep_f:
	jmp	.Lafter_compress

.Lno_compress:
	# f = 1.0
	movsd	.LC1.0(%rip), %xmm25
.Lafter_compress:
	# m = min(m, f)
	comisd	%xmm9, %xmm25
	jbe	.Lkeep_m
	movapd	%xmm25, %xmm9
.Lkeep_m:

	# End of inner loop body
	dec	%rbx
	jne	.Linner_loop
	add	$1, %rax		# ii++

	# flat[i] = m
	# flat is double array, so offset is i*8
	mov	%rdi, %r15
	shl	$3, %r15
	add	%r13, %r15
	movsd	%xmm9, (%r15)

	# i++
	add	$1, %rdi
	cmp	%r14, %rdi
	jl	.Louter_loop

.Ldone:
	leave
	ret

	.section .rodata
	.align 8
.LC085:	.quad	0x3FE5555555555555
.LC075:	.quad	0x3FE8000000000000
.LC1.0:	.quad	0x3FF0000000000000
.LC0.0:	.quad	0x0000000000000000
.LC025:	.quad	0x3FC0000000000000
.LC1e99:	.quad	0x0019555555555555
.LCsignmask:	.quad	0x7FFFFFFFFFFFFFFF
			.quad	0x7FFFFFFFFFFFFFFF
.LC010:	.quad	0x3FB999999999999A
.LC050:	.quad	0x3FD0000000000000

	.size spark_flattening, .-spark_flattening
	.ident "GCC: (Ubuntu) 11.4.0"
	.section .note.GNU-stack,"",@progbits
