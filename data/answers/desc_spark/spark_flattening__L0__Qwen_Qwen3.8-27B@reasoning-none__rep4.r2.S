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

	# Load constants into memory-friendly registers
	# We'll load them as needed or keep in registers.
	# Let's pre-load some constants.
	movsd	.LC085(%rip), %xmm6		# 0.85
	movsd	.LC075(%rip), %xmm7		# 0.75
	movsd	.LC1.0(%rip), %xmm0		# 1.0
	movsd	.LC0.0(%rip), %xmm1		# 0.0
	movsd	.LC025(%rip), %xmm2		# 0.25
	movsd	.LC1e99(%rip), %xmm3		# 1e-99
	movapd	.LCsignmask(%rip), %xmm4	# sign mask
	movsd	.LC010(%rip), %xmm5		# 0.10
	movsd	.LC050(%rip), %xmm8		# 0.50

	test	%r14, %r14
	jle	.Ldone

.Louter:
	movsd	.LC1.0(%rip), %xmm9		# m = 1.0
	# ii from i-1 to i+1
	# Use rax as ii, start at i-1
	sub	$1, %r14		# No, let me use a different counter.
	# Let me use rbx as i, and rcx as ii.
	# Actually, let me restructure.

.Louter2:
	mov	%r14, %rbx		# No, r14 is n. Let me use a loop counter differently.

	# Let me restart with proper loop structure.
	# i is in rdi initially, but we modified it? No, we saved n to r14.
	# Let me use rdi as the loop variable for i.
	# Actually, let me save n and use rdi as i.

.Louter_fix:
	mov	$0, %rdi
	mov	%r14, %rcx		# rcx = n for outer loop bound

.Louter_loop:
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
	add	%r12, %r15		# r15 = base

	# Load all needed values
	movsd	-10(%r15), %xmm10		# Q(ii-2, PRES)
	movsd	-3(%r15), %xmm11		# Q(ii-1, PRES)
	movsd	4(%r15), %xmm12		# Q(ii, PRES)
	movsd	11(%r15), %xmm13		# Q(ii+1, PRES)
	movsd	18(%r15), %xmm14		# Q(ii+2, PRES)
	movsd	5(%r15), %xmm15		# Q(ii, GAMC)
	movsd	-6(%r15), %xmm16		# Q(ii-1, VELX)
	movsd	8(%r15), %xmm17		# Q(ii+1, VELX)

	# dp = Q(ii+1, PRES) - Q(ii-1, PRES) = xmm13 - xmm11
	movapd	%xmm13, %xmm18
	subsd	%xmm11, %xmm18		# xmm18 = dp

	# dp2 = Q(ii+2, PRES) - Q(ii-2, PRES) = xmm14 - xmm10
	movapd	%xmm14, %xmm19
	subsd	%xmm10, %xmm19		# xmm19 = dp2

	# ad = |dp|
	movapd	%xmm18, %xmm20
	andpd	.LCsignmask(%rip), %xmm20		# xmm20 = ad

	# ad2 = |dp2|
	movapd	%xmm19, %xmm21
	andpd	.LCsignmask(%rip), %xmm21		# xmm21 = ad2

	# max_ad2 = (ad2 > 1e-99) ? ad2 : 1e-99
	comisd	%xmm3, %xmm21
	jg	.Luse_ad2
	movapd	%xmm3, %xmm21
.Luse_ad2:
	# beta = ad / max_ad2
	movapd	%xmm20, %xmm22
	divsd	%xmm21, %xmm22		# xmm22 = beta

	# z = ad / (GAMC * PRES) = ad / (xmm15 * xmm12)
	movapd	%xmm15, %xmm23
	mulsd	%xmm12, %xmm23		# xmm23 = GAMC * PRES
	movapd	%xmm20, %xmm24
	divsd	%xmm23, %xmm24		# xmm24 = z

	# f = (0.85 - beta) / 0.10
	movapd	%xmm6, %xmm25		# 0.85
	subsd	%xmm22, %xmm25		# xmm25 = 0.85 - beta
	divsd	%xmm5, %xmm25		# xmm25 = f = (0.85 - beta) / 0.10

	# Clamp f to [0, 1]
	movapd	%xmm25, %xmm26
	# f < 1.0?
	comisd	%xmm0, %xmm25
	jge	.Lf_ge_1
	movapd	%xmm25, %xmm26		# f < 1.0, use f
	jmp	.Lf_done
.Lf_ge_1:
	movapd	%xmm0, %xmm26		# f >= 1.0, f = 1.0
.Lf_done:
	# f > 0.0?
	comisd	%xmm1, %xmm26
	jle	.Lf_le_0
	movapd	%xmm26, %xmm25		# f > 0.0, keep
	jmp	.Lf_done2
.Lf_le_0:
	movapd	%xmm1, %xmm25		# f <= 0.0, f = 0.0
.Lf_done2:
	# xmm25 = f clamped

	# if Q(ii+1, VELX) < Q(ii-1, VELX):
	comisd	%xmm16, %xmm17		# compare VELX[i+1] with VELX[i-1]
	jnb	.Lno_compress

	# fz = (0.75 - z) / 0.50
	movapd	%xmm7, %xmm27		# 0.75
	subsd	%xmm24, %xmm27		# xmm27 = 0.75 - z
	divsd	%xmm8, %xmm27		# xmm27 = fz = (0.75 - z) / 0.50

	# Clamp fz to [0, 1]
	movapd	%xmm27, %xmm28
	comisd	%xmm0, %xmm27
	jge	.Lfz_ge_1
	movapd	%xmm27, %xmm28		# fz < 1.0, use fz
	jmp	.Lfz_done
.Lfz_ge_1:
	movapd	%xmm0, %xmm28		# fz >= 1.0, fz = 1.0
.Lfz_done:
	# fz > 0.0?
	comisd	%xmm1, %xmm28
	jle	.Lfz_le_0
	movapd	%xmm28, %xmm27		# fz > 0.0, keep
	jmp	.Lfz_done2
.Lfz_le_0:
	movapd	%xmm1, %xmm27		# fz <= 0.0, fz = 0.0
.Lfz_done2:
	# xmm27 = fz clamped

	# f = min(f, fz)
	comisd	%xmm25, %xmm27
	jbe	.Lkeep_f
	movapd	%xmm27, %xmm25
.Lkeep_f:
	jmp	.Lafter_compress
.Lno_compress:
	# f = 1.0
	movapd	%xmm0, %xmm25
.Lafter_compress:
	# m = min(m, f)
	comisd	%xmm9, %xmm25
	jbe	.Lkeep_m
	movapd	%xmm25, %xmm9
.Lkeep_m:

	# End of inner loop body
	dec	%rbx
	jne	.Linner_loop
	add	$1, %rax		# Not needed, but for clarity

	# flat[i] = m
	lea	%r13, %rax
	shl	$3, %rax
	add	%r13, %rax
	movsd	%xmm9, (%rax)

	# i++
	add	$1, %rdi
	cmp	%rcx, %rdi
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
