# spark_flattening(long n, const double *q, double *flat)
# SysV AMD64: rdi = n, rsi = q, rdx = flat
#
# Cell c starts at byte offset 56*(c+3) from q. Within a cell:
#   +8 = x-velocity, +32 = pressure, +40 = gamma.

	.text
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	testq	%rdi, %rdi
	jle	.Lret

	# Constants kept in registers:
	#   xmm12 = 0.85 - 0.75, xmm13 = 0.75 - 0.25, xmm9 = 0.0, xmm10 = 1.0
	movsd	c085(%rip), %xmm12
	subsd	c075(%rip), %xmm12
	movsd	c075(%rip), %xmm13
	subsd	c025(%rip), %xmm13
	xorpd	%xmm9, %xmm9
	movsd	one(%rip), %xmm10

	xorl	%r8d, %r8d              # i = 0
	leaq	112(%rsi), %r10         # start of cell i-1 (= cell index i+2)

.Louter:
	cmpq	%rdi, %r8
	jge	.Lret

	movsd	one(%rip), %xmm15       # acc = 1.0
	movq	%r10, %rax              # rax = start of cell j, j = i-1
	movl	$3, %ecx                # three values of j

.Lk:
	# Only j with u[j+1] < u[j-1] contributes; otherwise value is 1.
	movsd	-48(%rax), %xmm7        # u[j-1]
	ucomisd	64(%rax), %xmm7         # compare u[j-1] with u[j+1]
	jbe	.Lskip                  # not (u[j-1] > u[j+1]) -> skip

	# d = |p[j+1] - p[j-1]|
	movsd	88(%rax), %xmm0
	subsd	-24(%rax), %xmm0
	andpd	absmask(%rip), %xmm0    # xmm0 = d

	# denom = max(|p[j+2] - p[j-2]|, 1e-99)
	movsd	144(%rax), %xmm1
	subsd	-80(%rax), %xmm1
	andpd	absmask(%rip), %xmm1
	maxsd	tiny(%rip), %xmm1

	# beta = d / denom
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2            # xmm2 = beta

	# a = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
	movsd	c085(%rip), %xmm3
	subsd	%xmm2, %xmm3
	divsd	%xmm12, %xmm3
	maxsd	%xmm9, %xmm3
	minsd	%xmm10, %xmm3           # xmm3 = a

	# z = d / (gamma_j * p_j)
	movsd	40(%rax), %xmm4         # gamma_j
	mulsd	32(%rax), %xmm4         # gamma_j * p_j
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5            # xmm5 = z

	# b = min((0.75 - z) / (0.75 - 0.25), 1)
	movsd	c075(%rip), %xmm6
	subsd	%xmm5, %xmm6
	divsd	%xmm13, %xmm6
	minsd	%xmm10, %xmm6           # xmm6 = b

	# v = max(a, b); acc = min(acc, v)
	maxsd	%xmm6, %xmm3
	minsd	%xmm3, %xmm15

.Lskip:
	addq	$56, %rax               # next cell (j+1)
	decl	%ecx
	jnz	.Lk

	movsd	%xmm15, (%rdx,%r8,8)    # flat[i] = acc
	incq	%r8
	addq	$56, %r10               # next i
	jmp	.Louter

.Lret:
	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.balign 16
absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
one:
	.double	1.0
c025:
	.double	0.25
c075:
	.double	0.75
c085:
	.double	0.85
tiny:
	.double	1e-99

	.section .note.GNU-stack,"",@progbits
