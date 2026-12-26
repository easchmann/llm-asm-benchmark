	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
spark_shockdetect:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# %rdi = n
	# %rsi = q
	# %xmm0 = tiny
	# %rdx = shock

	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	%rdx, %r13
	movsd	%xmm0, %xmm6

	cmpq	$0, %rbx
	jle	.Ldone

	movq	$0, %r14

.Lloop:
	# %r14 = i
	imulq	$56, %r14, %r15
	leaq	(%r12,%r15), %rax

	# Cell i-1 at rax
	movsd	(%rax), %xmm0       # density[i-1]
	movsd	8(%rax), %xmm1       # u[i-1]
	movsd	32(%rax), %xmm2      # pressure[i-1]
	movsd	40(%rax), %xmm3      # gamma[i-1]

	# Cell i at rax+56
	movsd	56(%rax), %xmm4      # density[i]
	movsd	64(%rax), %xmm5      # u[i]
	movsd	88(%rax), %xmm7      # pressure[i]
	movsd	96(%rax), %xmm8      # gamma[i]

	# Cell i+1 at rax+112
	movsd	112(%rax), %xmm9     # density[i+1]
	movsd	120(%rax), %xmm10    # u[i+1]
	movsd	144(%rax), %xmm11    # pressure[i+1]
	movsd	152(%rax), %xmm12    # gamma[i+1]

	# Condition 1: 0.5 * |pres[i+1]-pres[i-1]| >= 0.5 * min(pres[i-1],pres[i],pres[i+1])
	# Simplifies to: |pres[i+1]-pres[i-1]| >= min(pres[i-1],pres[i],pres[i+1])

	# min_pressure = min(pres[i-1], pres[i], pres[i+1])
	movsd	%xmm2, %xmm13
	minsd	%xmm7, %xmm13
	minsd	%xmm11, %xmm13

	# abs(pres[i+1] - pres[i-1])
	movsd	%xmm11, %xmm14
	subsd	%xmm2, %xmm14        # pres[i+1] - pres[i-1]
	movapd	%xmm14, %xmm15
	pxor	%xmm3, %xmm3
	subsd	%xmm14, %xmm15       # - (pres[i+1] - pres[i-1])
	maxsd	%xmm15, %xmm14       # |pres[i+1] - pres[i-1]|

	# Check: |pres[i+1]-pres[i-1]| >= min_pressure
	ucomisd	%xmm13, %xmm14
	jb	.Lset_zero

	# Condition 2: (u[i+1] - u[i-1]) / 2 <= -0.1 * min_cs
	# i.e., (u[i+1] - u[i-1]) <= -0.2 * min_cs

	# Compute sound speeds
	# cs[j] = sqrt(gamma[j] * pressure[j] / density[j]) with density maxed to tiny

	# cs[i-1]
	movsd	%xmm0, %xmm13
	comisd	%xmm6, %xmm13       # compare density[i-1] with tiny
	jae	.Ld1ok
	movapd	%xmm6, %xmm13       # use tiny if density < tiny
.Ld1ok:
	movsd	%xmm3, %xmm14
	mulsd	%xmm2, %xmm14        # gamma[i-1] * pressure[i-1]
	divsd	%xmm13, %xmm14       # / density_max
	sqrtsd	%xmm14, %xmm14      # sqrt -> cs[i-1]

	# cs[i]
	movsd	%xmm4, %xmm13
	comisd	%xmm6, %xmm13
	jae	.Ld2ok
	movapd	%xmm6, %xmm13
.Ld2ok:
	movsd	%xmm8, %xmm15
	mulsd	%xmm7, %xmm15        # gamma[i] * pressure[i]
	divsd	%xmm13, %xmm15       # / density_max
	sqrtsd	%xmm15, %xmm15      # sqrt -> cs[i]
	minsd	%xmm15, %xmm14       # min(cs[i-1], cs[i])

	# cs[i+1]
	movsd	%xmm9, %xmm13
	comisd	%xmm6, %xmm13
	jae	.Ld3ok
	movapd	%xmm6, %xmm13
.Ld3ok:
	movsd	%xmm12, %xmm15
	mulsd	%xmm11, %xmm15       # gamma[i+1] * pressure[i+1]
	divsd	%xmm13, %xmm15       # / density_max
	sqrtsd	%xmm15, %xmm15      # sqrt -> cs[i+1]
	minsd	%xmm15, %xmm14       # min of all three

	# Compute (u[i+1] - u[i-1])
	movsd	%xmm10, %xmm13
	subsd	%xmm1, %xmm13        # u[i+1] - u[i-1]

	# Compute -0.2 * min_cs
	movapd	.Lconst_neg02, %xmm15
	mulsd	%xmm14, %xmm15      # -0.2 * min_cs

	# Check: (u[i+1] - u[i-1]) <= -0.2 * min_cs
	# i.e., xmm13 <= xmm15
	ucomisd	%xmm15, %xmm13
	jbe	.Lset_one

.Lset_zero:
	movq	$0, (%r13,%r14,8)
	jmp	.Lnext

.Lset_one:
	movq	$1, (%r13,%r14,8)
	jmp	.Lnext

.Lnext:
	incq	%r14
	cmpq	%rbx, %r14
	jl	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align 16
.Lconst_neg02:
	.long	0x00000000, 0xc0533334  # -0.2

	.section .note.GNU-stack,"",@progbits
