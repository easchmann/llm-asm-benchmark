	.text
	.globl	ni_flattening
	.p2align 4
ni_flattening:
	movq	%rdi, %r8        # n
	movq	%rsi, %r9        # q
	movq	%rdx, %r10       # flat

	movq	$0, %rcx         # i = 0

.L_loop:
	cmpq	%r8, %rcx
	jge	.L_done

	# base = q + 56*i
	# 56*i = (64 - 8)*i = 64*i - 8*i
	movq	%rcx, %rax
	salq	$3, %rax          # rax = 8*i
	leaq	(%r9, %rax, 8), %rax   # rax = q + 64*i
	movq	%rcx, %rax
	leaq	(%r9, %rax, 8), %rax   # wait, let me just compute 56*i differently

	# 56 = 7*8, so 56*i = 8*(7*i)
	movq	%rcx, %rax
	imulq	$7, %rax          # rax = 7*i
	salq	$3, %rax          # rax = 56*i
	leaq	(%r9, %rax, 1), %rax   # rax = q + 56*i

	# Load values
	# q[7*(i+2)+v] where cell i+2 is at offset 56*(i+2) from q
	# But our rax = q + 56*i
	# Cell i is at offset 56*(i+2) from q = 56*i + 112
	# So p[i] is at rax + 56*2 + 4*8 = rax + 112 + 32 = rax + 144
	# Let me re-derive:
	# Cell j (j from -2 to n+1) has data at q + 7*(j+2)*8 = q + 56*(j+2)
	# For cell i: q + 56*(i+2) = q + 56*i + 112
	# Fields within a cell: density(0), x-vel(1), y-vel(2), z-vel(3), pressure(4), gamma(5), energy(6)
	# Each field is 8 bytes
	# So for cell i at base = q + 56*(i+2):
	#   density: base + 0
	#   x-vel:   base + 8
	#   y-vel:   base + 16
	#   z-vel:   base + 24
	#   pressure: base + 32
	#   gamma:   base + 40
	#   energy:  base + 48

	# rax = q + 56*i
	# Cell i base = rax + 112
	# Cell i+1 base = rax + 168
	# Cell i-1 base = rax + 56
	# Cell i+2 base = rax + 224
	# Cell i-2 base = rax

	# p[i] = cell i, field 4: rax + 112 + 32 = rax + 144
	# gamma[i] = cell i, field 5: rax + 112 + 40 = rax + 152
	# u[i] (x-velocity) = cell i, field 1: rax + 112 + 8 = rax + 120
	# p[i+1] = cell i+1, field 4: rax + 168 + 32 = rax + 200
	# p[i-1] = cell i-1, field 4: rax + 56 + 32 = rax + 88
	# p[i+2] = cell i+2, field 4: rax + 224 + 32 = rax + 256
	# p[i-2] = cell i-2, field 4: rax + 0 + 32 = rax + 32
	# u[i+1] (x-velocity) = cell i+1, field 1: rax + 168 + 8 = rax + 176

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
	comisd	%xmm9, %xmm14        # Compare u[i+1] (xmm14) with 0 (xmm9)
	# If xmm14 < xmm9, CF=1
	jge	.L_no_cond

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
