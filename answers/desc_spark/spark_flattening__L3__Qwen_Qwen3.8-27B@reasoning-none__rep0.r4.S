	.text
	.globl spark_flattening
	.type spark_flattening, @function
	.p2align 4

spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$48, %rsp
	andq	$-16, %rsp

	movq	%rdi, %r12   # n
	movq	%rsi, %r13   # q
	movq	%rdx, %r14   # flat

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %r15    # i = 0

.Lloop_i:
	# Compute val(i-1), val(i), val(i+1) and find min
	# We'll compute each and keep track of min

	# Compute val for j = i-1
	movq	%r15, %rax
	leaq	-1(%rax), %r9
	call	.Lcompute_val
	movsd	%xmm0, -8(%rbp)

	# Compute val for j = i
	movq	%r15, %r9
	call	.Lcompute_val
	movsd	%xmm0, -16(%rbp)

	# Compute val for j = i+1
	leaq	1(%r15), %rax
	movq	%rax, %r9
	call	.Lcompute_val
	movsd	%xmm0, -24(%rbp)

	# min of three values
	movsd	-8(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-24(%rbp), %xmm1
	minsd	%xmm1, %xmm0

	# flat[i] = result
	leaq	(, %r15, 8), %rax
	addq	%r14, %rax
	movsd	%xmm0, (%rax)

	addq	$1, %r15
	cmpq	%r12, %r15
	jl	.Lloop_i

.Ldone:
	addq	$48, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# Helper: compute val(j) where j is in %r9
# Returns val(j) in %xmm0
# Uses %r13 as q base
# Clobbers many registers
.Lcompute_val:
	pushq	%rbx
	pushq	%rcx
	pushq	%rdx
	pushq	%r8
	pushq	%r10
	pushq	%r11
	subq	$16, %rsp
	andq	$-16, %rsp

	movq	%r9, %rbx      # %rbx = j
	# q base for cell j: q + 7*(j+3)*8 = q + 56*(j+3)
	# = q + 56*j + 168
	leaq	(%r13), %rcx
	imulq	$56, %rbx
	addq	$168, %rbx
	addq	%rcx, %rbx    # %rbx = &q[0 of cell j] = q + 7*(j+3)*8

	# Cell layout: 7 doubles per cell
	# index 0: density, 1: ux, 2: uy, 3: uz, 4: pressure, 5: gamma, 6: eint
	# Cell j is at offset 0
	# Cell j-1 is at offset -56
	# Cell j+1 is at offset +56
	# Cell j-2 is at offset -112
	# Cell j+2 is at offset +112

	# Load pressures:
	# p_{j-2} at rbx - 112 + 32 = rbx - 80
	# p_{j-1} at rbx - 56 + 32 = rbx - 24
	# p_j     at rbx + 32
	# p_{j+1} at rbx + 56 + 32 = rbx + 88
	# p_{j+2} at rbx + 112 + 32 = rbx + 144

	# Load ux:
	# ux_{j-1} at rbx - 56 + 8 = rbx - 48
	# ux_{j+1} at rbx + 56 + 8 = rbx + 64

	# Load gamma_j at rbx + 40

	movsd	-80(%rbx),  %xmm0   # p_{j-2}
	movsd	-24(%rbx),  %xmm1   # p_{j-1}
	movsd	32(%rbx),   %xmm2   # p_j
	movsd	88(%rbx),   %xmm3   # p_{j+1}
	movsd	144(%rbx),  %xmm4   # p_{j+2}
	movsd	-48(%rbx),  %xmm5   # ux_{j-1}
	movsd	64(%rbx),   %xmm6   # ux_{j+1}
	movsd	40(%rbx),   %xmm7   # gamma_j

	# d = |p_{j+1} - p_{j-1}| = |xmm3 - xmm1|
	movsd	%xmm3, %xmm8
	subsd	%xmm1, %xmm8        # xmm8 = p_{j+1} - p_{j-1}
	movq	$0x8000000000000000, %r11
	movq	%r11, %xmm9
	andpd	%xmm9, %xmm8        # xmm8 = |p_{j+1} - p_{j-1}| = d
	movsd	%xmm8, %xmm10      # keep d in xmm10

	# denom = max(|p_{j+2} - p_{j-2}|, 1e-99)
	movsd	%xmm4, %xmm11
	subsd	%xmm0, %xmm11       # xmm11 = p_{j+2} - p_{j-2}
	andpd	%xmm9, %xmm11      # xmm11 = |p_{j+2} - p_{j-2}|

	movsd	.Lone_e99(%rip), %xmm0
	ucomisd	%xmm0, %xmm11
	jae	.Ldenom_ok           # if |p_{j+2}-p_{j-2}| >= 1e-99, use it
	movsd	%xmm0, %xmm11      # else use 1e-99
.Ldenom_ok:
	# xmm11 = denom

	# beta = d / denom
	movsd	%xmm10, %xmm0      # xmm0 = d
	divsd	%xmm11, %xmm0      # xmm0 = beta

	# z = d / (gamma_j * p_j)
	mulsd	%xmm2, %xmm7       # xmm7 = gamma_j * p_j
	movsd	%xmm10, %xmm0      # xmm0 = d
	divsd	%xmm7, %xmm0      # xmm0 = z
	movsd	%xmm0, %xmm1      # xmm1 = z
	movsd	%xmm10, %xmm0      # restore d if needed, but we have beta and z

	# Check: ux_{j+1} < ux_{j-1}? i.e., xmm6 < xmm5
	ucomisd	%xmm5, %xmm6
	jae	.Lvel_ok             # if ux_{j+1} >= ux_{j-1}, val = 1

	# Otherwise compute:
	# term1 = (0.85 - beta) / 0.10, clamped to [0, 1]
	# term2 = (0.75 - z) / 0.50, capped at 1
	# val = max(term1, term2)

	# term1: beta is in ... we need to reload it
	# beta = d / denom, let's recompute or keep it
	# Let me recompute beta
	movsd	%xmm10, %xmm0      # d
	divsd	%xmm11, %xmm0      # xmm0 = beta

	movsd	.Ld_085(%rip), %xmm11
	subsd	%xmm0, %xmm11      # xmm11 = 0.85 - beta
	movsd	.Ld_010(%rip), %xmm0
	divsd	%xmm0, %xmm11      # xmm11 = (0.85 - beta) / 0.10

	# Clamp to [0, 1]
	movsd	.Ld_zero(%rip), %xmm0
	ucomisd	%xmm0, %xmm11
	jbe	.Lclamp_lo
	movsd	.Ld_one(%rip), %xmm0
	ucomisd	%xmm11, %xmm0
	jbe	.Lclamp_done
	movsd	.Ld_one(%rip), %xmm11
	jmp	.Lclamp_done
.Lclamp_lo:
	movsd	.Ld_zero(%rip), %xmm11
.Lclamp_done:
	# xmm11 = term1

	# term2: z is in xmm1
	movsd	.Ld_075(%rip), %xmm0
	subsd	%xmm1, %xmm0       # xmm0 = 0.75 - z
	movsd	.Ld_050(%rip), %xmm1
	divsd	%xmm1, %xmm0       # xmm0 = (0.75 - z) / 0.50

	# Cap at 1
	movsd	.Ld_one(%rip), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lcap_done
	movsd	.Ld_one(%rip), %xmm0
.Lcap_done:
	# xmm0 = term2

	# val = max(term1, term2) = max(xmm11, xmm0)
	maxsd	%xmm0, %xmm11     # xmm11 = max(term1, term2)
	movsd	%xmm11, %xmm0     # result in xmm0
	jmp	.Lcval_done

.Lvel_ok:
	movsd	.Ld_one(%rip), %xmm0

.Lcval_done:
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r8
	popq	%rdx
	popq	%rcx
	popq	%rbx
	ret

	.section .rodata
	.align 8
.Lone_e99:	.double	1e-99
.Ld_085:		.double	0.85
.Ld_075:		.double	0.75
.Ld_025:		.double	0.25
.Ld_one:		.double	1.0
.Ld_010:		.double	0.10
.Ld_050:		.double	0.50
.Ld_zero:		.double	0.0

	.section .note.GNU-stack, "", @progbits
