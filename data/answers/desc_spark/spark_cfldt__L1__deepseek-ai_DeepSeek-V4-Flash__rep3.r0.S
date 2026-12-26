	.globl spark_cfldt
	.text

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

spark_cfldt:
	pushq	%rbp
	movq	%rsp, %rbp

	# We'll use xmm2 as running maxrate. Initialize to 0.0
	xorpd	%xmm2, %xmm2

	# Prepare reciprocal of dx
	movsd	%xmm0, %xmm3
	movsd	%xmm0, %xmm4
	divsd	%xmm3, %xmm3     # dx / dx = 1.0
	movsd	%xmm3, %xmm4     # not needed; we'll use divsd later

	# We'll divide by dx later using divsd with xmm0.

	xorl	%eax, %eax      # loop counter i = 0

.Lloop:
	# Load pointer for cell i
	movq	%rsi, %rcx
	imulq	$56, %rax, %rdx   # 7 doubles = 56 bytes
	addq	%rdx, %rcx

	# Load rho = q[7*i]
	movsd	(%rcx), %xmm4      # rho

	# Load u = q[7*i+1]
	movsd	8(%rcx), %xmm5     # u

	# Load p = q[7*i+4]
	movsd	32(%rcx), %xmm6    # p

	# Load gamma = q[7*i+5]
	movsd	40(%rcx), %xmm7    # gamma

	# compute gamma * p
	mulsd	%xmm7, %xmm6       # gamma*p

	# divide by rho
	divsd	%xmm4, %xmm6       # gamma*p / rho

	# sqrt
	sqrtsd	%xmm6, %xmm6

	# add |u|
	movapd	%xmm5, %xmm7
	andpd	.Labsmask(%rip), %xmm7   # absolute value
	addsd	%xmm7, %xmm6           # |u| + sqrt(...)

	# multiply by (1/dx)
	divsd	%xmm0, %xmm6           # /dx

	# compare and update maxrate
	ucomisd	%xmm2, %xmm6
	jbe	.Lskip_update
	movapd	%xmm6, %xmm2
.Lskip_update:

	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lloop

	# Now maxrate = xmm2
	# if maxrate == 0 return DBL_MAX
	xorpd	%xmm3, %xmm3
	ucomisd	%xmm3, %xmm2
	je	.Lreturn_dblmax

	# else return cfl / maxrate
	movsd	%xmm1, %xmm0       # cfl
	divsd	%xmm2, %xmm0
	jmp	.Ldone

.Lreturn_dblmax:
	movq	.Ldblmax(%rip), %xmm0

.Ldone:
	popq	%rbp
	ret

	.section .rodata
.Labsmask:
	.quad	0x7FFFFFFFFFFFFFFF
.Ldblmax:
	.quad	0x7FEFFFFFFFFFFFFF   # DBL_MAX
