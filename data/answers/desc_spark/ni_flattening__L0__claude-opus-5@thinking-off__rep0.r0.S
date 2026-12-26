	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

ni_flattening:
	# rdi = n, rsi = q, rdx = flat
	testq	%rdi, %rdi
	jle	.Ldone

	# Constants into registers
	vmovsd	.LC_one(%rip),  %xmm8      # 1.0
	vmovsd	.LC_tiny(%rip), %xmm9      # 1e-99
	vmovsd	.LC_p85(%rip),  %xmm10     # 0.85
	vmovsd	.LC_i10(%rip),  %xmm11     # 10.0  (1/0.10)
	vmovsd	.LC_p75(%rip),  %xmm12     # 0.75
	vmovsd	.LC_i50(%rip),  %xmm13     # 2.0   (1/0.50)
	vpxor	%xmm14, %xmm14, %xmm14     # 0.0
	vmovapd	.LC_absmask(%rip), %xmm15  # abs mask

	xorl	%eax, %eax                 # i = 0
	leaq	(%rsi), %rcx               # running base pointer = q + 56*i

.Lloop:
	# dp = |Q(i+1,PRES) - Q(i-1,PRES)|
	vmovsd	200(%rcx), %xmm0
	vsubsd	88(%rcx), %xmm0, %xmm0
	vandpd	%xmm15, %xmm0, %xmm0       # dp

	# dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|
	vmovsd	256(%rcx), %xmm1
	vsubsd	32(%rcx), %xmm1, %xmm1
	vandpd	%xmm15, %xmm1, %xmm1       # dp2

	# denom = max(dp2, 1e-99)   -- C: (dp2 > 1e-99 ? dp2 : 1e-99)
	vmaxsd	%xmm9, %xmm1, %xmm1

	# b = dp / denom
	vdivsd	%xmm1, %xmm0, %xmm2        # b

	# z = dp / (gamc * pres)
	vmovsd	152(%rcx), %xmm3           # gamc
	vmulsd	144(%rcx), %xmm3, %xmm3    # gamc*pres
	vdivsd	%xmm3, %xmm0, %xmm3        # z

	# a = (0.85 - b) * 10 ; a = min(a,1) ; a = max(a,0)
	vsubsd	%xmm2, %xmm10, %xmm4
	vmulsd	%xmm11, %xmm4, %xmm4
	vminsd	%xmm8,  %xmm4, %xmm4       # C: a < 1.0 ? a : 1.0
	vmaxsd	%xmm14, %xmm4, %xmm4       # C: a > 0.0 ? a : 0.0

	# f = 1.0
	vmovapd	%xmm8, %xmm5

	# if (Q(i+1,VELX) < Q(i,VELX))
	vmovsd	176(%rcx), %xmm6           # u(i+1)
	vcomisd	120(%rcx), %xmm6           # compare with u(i)
	jae	.Lstore                    # also skips on unordered

	# fz = (0.75 - z) * 2 ; fz = min(fz, 1.0) ; f = max(a, fz)
	vsubsd	%xmm3, %xmm12, %xmm7
	vmulsd	%xmm13, %xmm7, %xmm7
	vminsd	%xmm8,  %xmm7, %xmm7       # C: fz < 1.0 ? fz : 1.0
	vmaxsd	%xmm7,  %xmm4, %xmm5       # C: a > fz ? a : fz

.Lstore:
	# flat[i] = min(f, 1.0)
	vminsd	%xmm8, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx,%rax,8)

	addq	$56, %rcx
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lloop

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.align	16
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LC_one:
	.double	1.0
.LC_tiny:
	.double	1e-99
.LC_p85:
	.double	0.85
.LC_i10:
	.double	10.0
.LC_p75:
	.double	0.75
.LC_i50:
	.double	2.0

	.section	.note.GNU-stack,"",@progbits
