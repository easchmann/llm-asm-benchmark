	.text
	.globl spark_flattening
	.type spark_flattening, @function

spark_flattening:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%r8
	subq	$32, %rsp

	movq	%rdi, %r12   # n
	movq	%rsi, %r13   # q
	movq	%rdx, %r14   # flat

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %r15    # i = 0

.Lloop_i:
	# Compute val(i-1), val(i), val(i+1)
	# Store in local vars, take min, store to flat[i]

	# val(i-1)
	leaq	-1(%r15), %rax
	call	.Lcompute_val
	movsd	%xmm0, -8(%rbp)

	# val(i)
	movq	%r15, %rax
	call	.Lcompute_val
	movsd	%xmm0, -16(%rbp)

	# val(i+1)
	leaq	1(%r15), %rax
	call	.Lcompute_val
	movsd	%xmm0, -24(%rbp)

	# min of three
	movsd	-8(%rbp), %xmm0
	movsd	-16(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	-24(%rbp), %xmm1
	minsd	%xmm1, %xmm0

	# flat[i]
	leaq	(, %r15, 8), %rax
	addq	%r14, %rax
	movsd	%xmm0, (%rax)

	addq	$1, %r15
	cmpq	%r12, %r15
	jl	.Lloop_i

.Ldone:
	addq	$32, %rsp
	popq	%r8
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

# Helper: compute val(j) where j is in %rax
# Returns val(j) in %xmm0
# Clobbers xmm0-xmm15, rbx, rcx, rdx, r9, r10, r11, r8
.Lcompute_val:
	pushq	%rbx
	pushq	%rcx
	pushq	%rdx
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%r8
	subq	$16, %rsp

	# %rax = j
	# q is in %r13
	# Cell k is at q + 56*(k+3)
	# For cell index k, field v is at offset 8*v within the cell

	# We need for val(j):
	# p_{j+2}: cell j+2, field 4 (pressure) -> offset 56*(j+2+3) + 32 = 56*(j+5) + 32
	# p_{j-2}: cell j-2, field 4 -> offset 56*(j-2+3) + 32 = 56*(j+1) + 32
	# p_{j+1}: cell j+1, field 4 -> offset 56*(j+1+3) + 32 = 56*(j+4) + 32
	# p_{j-1}: cell j-1, field 4 -> offset 56*(j-1+3) + 32 = 56*(j+2) + 32
	# p_j:     cell j, field 4 -> offset 56*(j+3) + 32
	# ux_{j+1}: cell j+1, field 1 -> offset 56*(j+4) + 8
	# ux_{j-1}: cell j-1, field 1 -> offset 56*(j+2) + 8
	# gamma_j:  cell j, field 5 -> offset 56*(j+3) + 40

	# Let base = 56*j + q
	movq	%rax, %rbx
	imulq	$56, %rbx
	addq	%r13, %rbx    # %rbx = q + 56*j

	# p_{j+2} = %rbx + 56*5 + 32 = %rbx + 280 + 32 = %rbx + 312
	# p_{j-2} = %rbx + 56*1 + 32 = %rbx + 56 + 32 = %rbx + 88
	# p_{j+1} = %rbx + 56*4 + 32 = %rbx + 224 + 32 = %rbx + 256
	# p_{j-1} = %rbx + 56*2 + 32 = %rbx + 112 + 32 = %rbx + 144
	# p_j     = %rbx + 56*3 + 32 = %rbx + 168 + 32 = %rbx + 200
	# ux_{j+1}= %rbx + 56*4 + 8 = %rbx + 224 + 8 = %rbx + 232
	# ux_{j-1}= %rbx + 56*2 + 8 = %rbx + 112 + 8 = %rbx + 120
	# gamma_j = %rbx + 56*3 + 40 = %rbx + 168 + 40 = %rbx + 208

	movsd	312(%rbx), %xmm0   # p_{j+2}
	movsd	88(%rbx),  %xmm1   # p_{j-2}
	movsd	256(%rbx), %xmm2   # p_{j+1}
	movsd	144(%rbx), %xmm3   # p_{j-1}
	movsd	200(%rbx), %xmm4   # p_j
	movsd	232(%rbx), %xmm5   # ux_{j+1}
	movsd	120(%rbx), %xmm6   # ux_{j-1}
	movsd	208(%rbx), %xmm7   # gamma_j

	# d = |p_{j+1} - p_{j-1}|
	subsd	%xmm3, %xmm2        # xmm2 = p_{j+1} - p_{j-1}
	# abs
	movq	$0x8000000000000000, %r11
	movq	%r11, %xmm9
	andnpd	%xmm9, %xmm2       # xmm2 = |p_{j+1} - p_{j-1}| = d
	movsd	%xmm2, %xmm10      # xmm10 = d

	# denom = max(|p_{j+2} - p_{j-2}|, 1e-99)
	subsd	%xmm1, %xmm0        # xmm0 = p_{j+2} - p_{j-2}
	andnpd	%xmm9, %xmm0       # xmm0 = |p_{j+2} - p_{j-2}|
	
	# Compare with 1e-99
	movsd	.Lone_e99(%rip), %xmm11
	ucomisd	%xmm11, %xmm0
	jbe	.Ldenom_ok           # if xmm0 >= 1e-99, use xmm0
	movsd	%xmm11, %xmm0      # else use 1e-99
.Ldenom_ok:
	# xmm0 = denom

	# beta = d / denom
	divsd	%xmm0, %xmm10      # xmm10 = beta

	# z = d / (gamma_j * p_j)
	mulsd	%xmm4, %xmm7       # xmm7 = gamma_j * p_j
	movsd	%xmm10, %xmm11
	# Wait, xmm10 is d, but I already used it for beta. Let me reload.
	# Actually, I need d again. Let me recompute or save it.
	# I'll recompute d.
	
	# Actually, let me save d before computing beta.
	# Let me restructure.

	# Let me redo this more carefully.
	# I'll save d in a different register.

	# Actually, I already have d in xmm2 (before it was used for beta).
	# Wait, I moved d to xmm10, then divided xmm10 by xmm0 to get beta.
	# So xmm10 is now beta. I need d for z.
	
	# Let me reload d or save it.
	# I'll just recompute or save. Let me save d.

	# Actually, let me restructure: compute d, save it, then use it for both.

	# This is getting messy. Let me rewrite.

	movsd	%xmm2, %xmm11      # Wait, xmm2 was overwritten. 

	# I think I made an error. Let me just recompute d.
	# Actually, I still have the original p values? No, I overwrote xmm2.
	# Let me reload p_{j+1} and p_{j-1}.
	movsd	256(%rbx), %xmm2   # p_{j+1}
	movsd	144(%rbx), %xmm3   # p_{j-1}
	subsd	%xmm3, %xmm2
	andnpd	%xmm9, %xmm2       # xmm2 = d again
	# Now compute z
	mulsd	%xmm4, %xmm7       # xmm7 = gamma_j * p_j
	divsd	%xmm7, %xmm2       # xmm2 = z

	# Check: ux_{j+1} < ux_{j-1}?
	# xmm5 = ux_{j+1}, xmm6 = ux_{j-1}
	ucomisd	%xmm6, %xmm5
	jae	.Lvel_ok              # if ux_{j+1} >= ux_{j-1}, val = 1
	# Otherwise, compute the complex value

	# term1 = (0.85 - beta) / 0.10, clamped to [0, 1]
	# beta is in xmm10
	movsd	.Ld_085(%rip), %xmm11
	subsd	%xmm10, %xmm11     # xmm11 = 0.85 - beta
	movsd	.Ld_010(%rip), %xmm0
	divsd	%xmm0, %xmm11     # xmm11 = (0.85 - beta) / 0.10

	# Clamp to [0, 1]
	# If xmm11 < 0, set to 0
	movsd	.Ld_zero(%rip), %xmm0
	ucomisd	%xmm0, %xmm11
	jbe	.Lclamp_lo          # if xmm11 <= 0, set to 0
	movsd	.Ld_one(%rip), %xmm0
	ucomisd	%xmm11, %xmm0
	jbe	.Lclamp_lo          # if 1 >= xmm11, keep xmm11
	movsd	.Ld_one(%rip), %xmm11 # else set to 1
	jmp	.Lclamp_done
.Lclamp_lo:
	movsd	.Ld_zero(%rip), %xmm11
.Lclamp_done:
	# Now xmm11 = term1 (clamped)

	# term2 = (0.75 - z) / 0.50, capped at 1
	# z is in xmm2
	movsd	.Ld_075(%rip), %xmm0
	subsd	%xmm2, %xmm0       # xmm0 = 0.75 - z
	movsd	.Ld_050(%rip), %xmm1
	divsd	%xmm1, %xmm0       # xmm0 = (0.75 - z) / 0.50

	# Cap at 1: if xmm0 > 1, set to 1
	movsd	.Ld_one(%rip), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lcap_ok
	movsd	.Ld_one(%rip), %xmm0
.Lcap_ok:
	# xmm0 = term2 (capped at 1)

	# val_j = max(term1, term2)
	# term1 in xmm11, term2 in xmm0
	maxsd	%xmm0, %xmm11     # xmm11 = max(term1, term2)
	movsd	%xmm11, %xmm0     # result in xmm0
	jmp	.Lcval_done

.Lvel_ok:
	# val_j = 1
	movsd	.Ld_one(%rip), %xmm0

.Lcval_done:
	addq	$16, %rsp
	popq	%r8
	popq	%r11
	popq	%r10
	popq	%r9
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

	.size spark_flattening, .-spark_flattening
