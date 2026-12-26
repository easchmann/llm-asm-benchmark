	.text
	.globl	ni_flattening
	.p2align	4
ni_flattening:
	movq	%rdi, %r8
	movq	%rsi, %r9
	movq	%rdx, %r10

	# Preload constants
	movsd	.LLC_1e99(%rip), %xmm0
	movsd	.LLC_010(%rip), %xmm1
	movsd	.LLC_085(%rip), %xmm2
	movsd	.LLC_050(%rip), %xmm3
	movsd	.LLC_075(%rip), %xmm4
	movsd	.LLC_10(%rip), %xmm5
	movsd	.LLC_00(%rip), %xmm6
	movdqa	.LLC_signmask(%rip), %xmm7
	# Save xmm7 (sign mask) - we'll reload from memory if needed
	# Actually, let's just use memory loads for constants to keep registers free

	movq	$0, %rcx
.L_loop:
	cmpq	%r8, %rcx
	jge	.L_done

	# rax = q + 56*i
	leaq	(%r9, %rcx, 56), %rax

	# Load values
	movsd	144(%rax), %xmm7      # p[i]
	movsd	152(%rax), %xmm8      # gamma[i]
	movsd	120(%rax), %xmm9      # u[i]
	movsd	88(%rax),  %xmm10     # p[i-1]
	movsd	200(%rax), %xmm11     # p[i+1]
	movsd	32(%rax),  %xmm12     # p[i-2]
	movsd	256(%rax), %xmm13     # p[i+2]
	movsd	176(%rax), %xmm14     # u[i+1]

	# d1 = |p[i+1] - p[i-1]|
	subsd	%xmm10, %xmm11
	movsd	%xmm11, %xmm15
	andpd	.LLC_signmask(%rip), %xmm15
	# xmm15 = d1

	# d2 = |p[i+2] - p[i-2]|
	subsd	%xmm12, %xmm13
	movsd	%xmm13, %xmm11
	andpd	.LLC_signmask(%rip), %xmm11
	# xmm11 = d2

	# max_d2 = max(d2, 1e-99)
	maxsd	.LLC_1e99(%rip), %xmm11

	# b = d1 / max_d2
	movsd	%xmm15, %xmm0
	divsd	%xmm11, %xmm0
	# xmm0 = b

	# z = d1 / (gamma[i] * p[i])
	mulsd	%xmm8, %xmm7          # xmm7 = gamma[i] * p[i]
	movsd	%xmm15, %xmm1
	divsd	%xmm7, %xmm1
	# xmm1 = z

	# a = max(0, min(1, (0.85 - b) / 0.10))
	movsd	.LLC_085(%rip), %xmm8
	subsd	%xmm0, %xmm8          # xmm8 = 0.85 - b
	movsd	.LLC_010(%rip), %xmm9
	divsd	%xmm9, %xmm8          # xmm8 = (0.85-b)/0.10
	movsd	.LLC_10(%rip), %xmm9
	minsd	%xmm9, %xmm8          # xmm8 = min(1, ...)
	movsd	.LLC_00(%rip), %xmm9
	maxsd	%xmm9, %xmm8          # xmm8 = a

	# Check u[i+1] < u[i]
	comisd	%xmm9, %xmm14        # Compare u[i+1] (xmm14) with u[i] (xmm9)
	# Wait, I need to reload u[i] since I overwrote xmm9
	# Let me reload
	movsd	120(%rax), %xmm9      # u[i]
	comisd	%xmm9, %xmm14        # xmm14 (u[i+1]) vs xmm9 (u[i])
	# If xmm14 < xmm9, CF=1
	jae	.L_no_cond

	# f = max(a, min(1, (0.75 - z) / 0.50))
	movsd	.LLC_075(%rip), %xmm11
	subsd	%xmm1, %xmm11         # xmm11 = 0.75 - z
	movsd	.LLC_050(%rip), %xmm12
	divsd	%xmm12, %xmm11        # xmm11 = (0.75-z)/0.50
	movsd	.LLC_10(%rip), %xmm13
	minsd	%xmm13, %xmm11        # xmm11 = min(1, ...)
	maxsd	%xmm8, %xmm11         # xmm11 = max(a, ...) = f
	movsd	%xmm11, %xmm15        # f in xmm15
	jmp	.L_store

.L_no_cond:
	movsd	.LLC_10(%rip), %xmm15  # f = 1.0

.L_store:
	# flat[i] = min(1, f)
	movsd	.LLC_10(%rip), %xmm0
	minsd	%xmm0, %xmm15
	movsd	%xmm15, (%r10, %rcx, 8)

	incq	%rcx
	jmp	.L_loop

.L_done:
	ret

	.section .rodata
	.p2align 3
.LLC_1e99:  .double 1e-99
.LLC_010:   .double 0.10
.LLC_085:   .double 0.85
.LLC_050:   .double 0.50
.LLC_075:   .double 0.75
.LLC_10:    .double 1.0
.LLC_00:    .double 0.0
.LLC_signmask: .quad 0x7FFFFFFFFFFFFFFF
