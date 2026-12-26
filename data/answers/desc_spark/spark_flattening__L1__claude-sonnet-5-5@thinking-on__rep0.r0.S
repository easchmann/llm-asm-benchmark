	.text
	.globl spark_flattening
	.type spark_flattening, @function

# f(j) for the cell at pointer r8 (= q + 56*(j+3)); result in xmm1
.macro FLAT_F
	movsd	88(%r8), %xmm0
	subsd	-24(%r8), %xmm0
	andpd	%xmm13, %xmm0          # d1
	movsd	144(%r8), %xmm1
	subsd	-80(%r8), %xmm1
	andpd	%xmm13, %xmm1
	maxsd	%xmm15, %xmm1          # max(d2,1e-99)
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2           # beta
	movapd	%xmm8, %xmm3
	subsd	%xmm2, %xmm3
	divsd	%xmm10, %xmm3
	minsd	%xmm12, %xmm3
	maxsd	%xmm14, %xmm3          # f
	movsd	40(%r8), %xmm1
	mulsd	32(%r8), %xmm1
	divsd	%xmm1, %xmm0           # z
	movapd	%xmm9, %xmm1
	subsd	%xmm0, %xmm1
	divsd	%xmm11, %xmm1
	minsd	%xmm12, %xmm1
	maxsd	%xmm3, %xmm1           # f2
	movsd	64(%r8), %xmm2
	cmpltsd	-48(%r8), %xmm2        # u[j+1] < u[j-1]
	andpd	%xmm2, %xmm1
	andnpd	%xmm12, %xmm2
	orpd	%xmm2, %xmm1           # result
.endm

spark_flattening:
	movsd	.Lc085(%rip), %xmm8
	movsd	.Lc075(%rip), %xmm9
	movapd	%xmm8, %xmm10
	subsd	%xmm9, %xmm10          # 0.85-0.75
	movapd	%xmm9, %xmm11
	subsd	.Lc025(%rip), %xmm11   # 0.75-0.25
	movsd	.Lone(%rip), %xmm12
	movsd	.Labs(%rip), %xmm13
	xorpd	%xmm14, %xmm14
	movsd	.Ltiny(%rip), %xmm15

	leaq	112(%rsi), %r8         # j = -1
	FLAT_F
	movapd	%xmm1, %xmm4
	leaq	168(%rsi), %r8         # j = 0
	FLAT_F
	movapd	%xmm1, %xmm5
	leaq	224(%rsi), %r8         # j = 1
	xorl	%ecx, %ecx
.Lloop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	FLAT_F
	movapd	%xmm4, %xmm6
	minsd	%xmm5, %xmm6
	minsd	%xmm1, %xmm6
	movsd	%xmm6, (%rdx,%rcx,8)
	movapd	%xmm5, %xmm4
	movapd	%xmm1, %xmm5
	addq	$56, %r8
	incq	%rcx
	jmp	.Lloop
.Ldone:
	ret
	.size spark_flattening, .-spark_flattening

	.section .rodata
	.align 16
.Labs:	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff
.Lc085:	.double 0.85
.Lc075:	.double 0.75
.Lc025:	.double 0.25
.Lone:	.double 1.0
.Ltiny:	.double 1e-99

	.section .note.GNU-stack,"",@progbits
