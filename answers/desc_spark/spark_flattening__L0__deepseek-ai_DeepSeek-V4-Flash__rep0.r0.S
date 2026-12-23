	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

spark_flattening:
	# System V: rdi = n, rsi = q, rdx = flat
	# We'll use r8 = base pointer for q + 7*3*8 (offset to cell index 0)
	# r9 = temp for indexing

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# We need to constantly access q[7*(i+3)+v] with i from -2 .. n+1 in loops.
	# In practice we'll compute addresses directly.
	movq	%rdi, %r13          # n
	movq	%rsi, %r12          # q
	movq	%rdx, %r14          # flat

	# Loop over i 0..n-1
	xorl	%r15d, %r15d        # i = 0
.Louter:
	cmpq	%r13, %r15
	jge	.Ldone

	# initialize m = 1.0
	movsd	.Lone(%rip), %xmm15   # m

	# loop ii = i-1 .. i+1
	movq	%r15, %rax
	decq	%rax               # ii = i-1
	leaq	-1(%r15), %rbx     # will increment
.Lii_loop:
	cmpq	%r15, %rbx
	je	.Lii_end_check_inc
	# continue normal
	
	# We'll compute all values for current ii.
	# Local vars:
	#   ii stored in %rbx
	#   base offset for q[7*(ii+3)] = (ii+3)*7*8
	leaq	3(%rbx), %rcx        # ii+3
	imulq	$7, %rcx, %rcx
	leaq	(%r12,%rcx,8), %r8   # r8 = &q[7*(ii+3)]

	# dp = q[7*(ii+1)+PRES] - q[7*(ii-1)+PRES]
	# index ((ii+1)+3)*7 = (ii+4)*7
	movq	%rbx, %rax
	addq	$4, %rax
	imulq	$7, %rax, %rax
	movsd	(%r12,%rax,8), %xmm0   # q[ii+4][PRES]
	leaq	2(%rbx), %rcx          # ii-1+3 = ii+2
	imulq	$7, %rcx, %rcx
	subsd	(%r12,%rcx,8), %xmm0   # dp

	# dp2 = q[7*(ii+2)+PRES] - q[7*(ii-2)+PRES]
	movq	%rbx, %rax
	addq	$5, %rax
	imulq	$7, %rax, %rax
	movsd	(%r12,%rax,8), %xmm1
	leaq	1(%rbx), %rcx
	imulq	$7, %rcx, %rcx
	subsd	(%r12,%rcx,8), %xmm1   # dp2

	# ad = abs(dp)
	movapd	%xmm0, %xmm2
	andpd	.Labsmask(%rip), %xmm2

	# ad2 = abs(dp2)
	movapd	%xmm1, %xmm3
	andpd	.Labsmask(%rip), %xmm3

	# beta = ad / max(ad2, 1e-99)
	movsd	.Ltiny(%rip), %xmm4
	maxsd	%xmm4, %xmm3
	divsd	%xmm3, %xmm2          # beta

	# z = ad / (Q(ii, GAMC) * Q(ii, PRES))
	# load gamma and press at cell ii: offsets (ii+3)*7 + GAMC(=5) and +PRES(=4)
	leaq	3(%rbx), %rcx
	imulq	$7, %rcx, %rcx
	movsd	5(%r12,%rcx,8), %xmm5   # gamma
	mulsd	4(%r12,%rcx,8), %xmm5   # gamma * pressure
	divsd	%xmm5, %xmm2           # z = ad / (gamma*p)

	# f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta)/0.10
	movsd	.Lc085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	mulsd	.Lten(%rip), %xmm5     # *10.0  (since 1/0.1)
	# clamp f to [0,1]
	movsd	.Lone(%rip), %xmm6
	minsd	%xmm6, %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5

	# Check velocity: Q(ii+1, VELX) < Q(ii-1, VELX)
	# Q(ii+1) index = (ii+4)*7 + VELX(=1)
	movq	%rbx, %rax
	addq	$4, %rax
	imulq	$7, %rax, %rax
	movsd	1(%r12,%rax,8), %xmm6
	# Q(ii-1) index = (ii+2)*7 + VELX
	movq	%rbx, %rax
	addq	$2, %rax
	imulq	$7, %rax, %rax
	comisd	1(%r12,%rax,8), %xmm6   # compare xmm6 (left) with mem (right)
	jae	.Lelse_branch

	# if <: compute fz = (0.75 - z)/(0.75 - 0.25) = (0.75 - z)/0.50
	movsd	.Lc075(%rip), %xmm7
	subsd	%xmm2, %xmm7
	mulsd	.Ltwo(%rip), %xmm7      # /0.5 = *2
	# clamp to [0,1]
	movsd	.Lone(%rip), %xmm8
	minsd	%xmm8, %xmm7
	xorpd	%xmm8, %xmm8
	maxsd	%xmm8, %xmm7
	# f = max(f, fz)
	maxsd	%xmm7, %xmm5
	jmp	.Lafter_vel

.Lelse_branch:
	movsd	.Lone(%rip), %xmm5     # f = 1.0

.Lafter_vel:
	# m = min(m, f)
	minsd	%xmm5, %xmm15

	# increment ii
	incq	%rbx
.Lii_loop_check:
	leaq	1(%r15), %rax
	cmpq	%rax, %rbx
	jle	.Lii_loop
	# note: loop goes from i-1 to i+1 inclusive

	# store flat[i] = m
	movsd	%xmm15, (%r14,%r15,8)
	incq	%r15
	jmp	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.Lone:	.double	1.0
.Lc085:	.double	0.85
.Lc075:	.double	0.75
.Lten:	.double	10.0
.Ltwo:	.double	2.0
.Ltiny:	.double	1e-99
.Labsmask:
	.quad	0x7fffffffffffffff
	.size	spark_flattening, .-spark_flattening
