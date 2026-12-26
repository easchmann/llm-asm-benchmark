	.text
	.globl spark_cfldt
	.type spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl

spark_cfldt:
	# Prologue
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13

	# Compute 1/dx
	movapd %xmm0, %xmm8
	movsd .Lone(%rip), %xmm9
	divsd %xmm8, %xmm9      # xmm9 = 1/dx

	# Initialize maxrate = 0
	xorpd %xmm2, %xmm2

	# Loop counter
	xorq %rcx, %rcx

.Lloop:
	cmpq %rdi, %rcx
	jge .Ldone

	# ptr = q + 7*i*8
	movq %rcx, %rax
	imulq $7, %rax
	shlq $3, %rax
	addq %rsi, %rax

	# Load rho, u, p, gamma
	movsd (%rax), %xmm3      # rho
	movsd 8(%rax), %xmm4     # u
	movsd 32(%rax), %xmm5    # p
	movsd 40(%rax), %xmm6    # gamma

	# |u|
	movapd %xmm4, %xmm7
	andpd .Labs_mask(%rip), %xmm7

	# gamma * p / rho
	mulsd %xmm6, %xmm5
	divsd %xmm3, %xmm5
	sqrtsd %xmm5, %xmm5

	# rate = (|u| + sqrt(...)) * (1/dx)
	addsd %xmm7, %xmm5
	mulsd %xmm9, %xmm5

	# maxrate update
	ucomisd %xmm2, %xmm5
	jbe .Lcontinue
	movapd %xmm5, %xmm2

.Lcontinue:
	incq %rcx
	jmp .Lloop

.Ldone:
	# if maxrate == 0 -> return DBL_MAX
	xorpd %xmm3, %xmm3
	ucomisd %xmm3, %xmm2
	je .Lreturn_dbl_max

	# return cfl / maxrate
	movapd %xmm1, %xmm0
	divsd %xmm2, %xmm0
	jmp .Lcleanup

.Lreturn_dbl_max:
	movq .Ldbl_max(%rip), %rax
	movq %rax, %xmm0

.Lcleanup:
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.section .rodata
	.align 8
.Labs_mask:
	.quad 0x7FFFFFFFFFFFFFFF
.Lone:
	.double 1.0
.Ldbl_max:
	.quad 0x7FEFFFFFFFFFFFFF
	.size spark_cfldt, .-spark_cfldt
