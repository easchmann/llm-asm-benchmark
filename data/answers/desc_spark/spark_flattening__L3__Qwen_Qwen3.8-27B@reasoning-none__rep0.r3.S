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
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%r8
	subq	$32, %rsp
	andq	$-16, %rsp  # align stack to 16 bytes for safety

	movq	%rdi, %r12   # n
	movq	%rsi, %r13   # q
	movq	%rdx, %r14   # flat

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %r15    # i = 0
	movq	$0, %r8      # loop counter

.Lloop_i:
	# Compute val(i-1)
	leaq	-1(%r15), %rax
	movq	%rax, %r9
	call	.Lcompute_val
	movsd	%xmm0, -8(%rbp)

	# Compute val(i)
	movq	%r15, %r9
	call	.Lcompute_val
	movsd	%xmm0, -16(%rbp)

	# Compute val(i+1)
	leaq	1(%r15), %rax
	movq	%rax, %r9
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
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# Helper: compute val(j) where j is in %r9
# Returns val(j) in %xmm0
# Clobbers xmm0-xmm15, rbx, rcx, rdx, r9, r10, r11, r8
# Uses %r13 as q base (callee-saved, preserved by caller)
.Lcompute_val:
	pushq	%rbx
	pushq	%rcx
	pushq	%rdx
	pushq	%r10
	pushq	%r11
	pushq	%r8
	subq	$16, %rsp
	andq	$-16, %rsp

	movq	%r9, %rbx      # %rbx = j
	imulq	$56, %rbx
	addq	%r13, %rbx    # %rbx = q + 56*j

	# Load all needed values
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
	movq	$0x8000000000000000, %r11
	movq	%r11, %xmm9
	andnpd	%xmm9, %xmm2       # xmm2 = |p_{j+1} - p_{j-1}| = d
	movsd	%xmm2, %xmm10      # xmm10 = d

	# denom = max(|p_{j+2} - p_{j-2}|, 1e-99)
	subsd	%xmm1, %xmm0        # xmm0 = p_{j+2} - p_{j-2}
	andnpd	%xmm9, %xmm0       # xmm0 = |p_{j+2} - p_{j-2}|
	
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
	divsd	%xmm7, %xmm10      # Wait, we need z = d / (gamma*p), not beta. Let me recompute.
	
	# Actually, let me recompute z properly:
	# z = d / (gamma_j * p_j)
	# d is in xmm10 before beta division? No, xmm10 was d, then we divided by denom to get beta.
	# Let me reload d or keep it separately.
	
	# Let me redo:
	# We need:
	# beta = d / denom
	# z = d / (gamma_j * p_j)
	
	# Reload d
	movsd	256(%rbx), %xmm10  # p_{j+1}
	subsd	%xmm3, %xmm10      # p_{j+1} - p_{j-1}
	andnpd	%xmm9, %xmm10     # d again
	movsd	%xmm10, %xmm8      # keep d in xmm8

	# beta = d / denom (denom is still in xmm0)
	divsd	%xmm0, %xmm8       # xmm8 = beta

	# z = d / (gamma_j * p_j)
	mulsd	%xmm4, %xmm7       # xmm7 = gamma_j * p_j
	divsd	%xmm7, %xmm10      # xmm10 = z

	# Check: ux_{j+1} < ux_{j-1}?
	ucomisd	%xmm6, %xmm5
	jae	.Lvel_ok              # if ux_{j+1} >= ux_{j-1}, val = 1
	# Otherwise, compute the complex value

	# term1 = (0.85 - beta) / 0.10, clamped to [0, 1]
	# beta is in xmm8
	movsd	.Ld_085(%rip), %xmm11
	subsd	%xmm8, %xmm11     # xmm11 = 0.85 - beta
	movsd	.Ld_010(%rip), %xmm0
	divsd	%xmm0, %xmm11     # xmm11 = (0.85 - beta) / 0.10

	# Clamp to [0, 1]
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
	# z is in xmm10
	movsd	.Ld_075(%rip), %xmm0
	subsd	%xmm10, %xmm0       # xmm0 = 0.75 - z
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
