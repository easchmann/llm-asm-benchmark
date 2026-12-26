	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	andq	$-32, %rsp

	movq	%rdi, %r12    # n
	movq	%rsi, %r13    # q
	movq	%rcx, %r14    # tiny
	movsd	%xmm0, -8(%rsp)  # tiny (double) - wait, let me re-read

	# Actually, let me re-read the calling convention:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# System V: rdi=n, rsi=q, rdx=tiny(long? no, double), rcx=shock
	# Wait, tiny is a double. In x86-64 System V, doubles are passed in xmm registers.
	# So: rdi=n, rsi=q, xmm0=tiny, rdx=shock? No wait...
	# Let me think again. The function signature is:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# Parameters: n (long, rdi), q (ptr, rsi), tiny (double, xmm0), shock (ptr, rdx)
	# Yes, that's correct for System V.

	# So: rdi=n, rsi=q, xmm0=tiny, rdx=shock

spark_shockdetect:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	andq	$-32, %rsp

	movq	%rdi, %r12    # n
	movq	%rsi, %r13    # q
	movq	%rdx, %r14    # shock
	movsd	%xmm0, -8(%rsp)  # store tiny

	# Allocate buffer for c[] of size (n+2) doubles
	# n+2 elements, each 8 bytes = 8*(n+2)
	movq	%r12, %rax
	addq	$2, %rax
	movsd	-8(%rbp), %xmm15  # tiny
	movq	%rax, %rdx
	salq	$3, %rdx           # rdx = 8*(n+2)
	# Round up to multiple of 32 for alignment
	movq	%rdx, %rax
	leaq	31(%rax), %rax
	andq	$-32, %rax
	subq	%rax, %rsp
	movq	%rsp, %r15          # r15 = pointer to c buffer

	# Compute c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny)) for j = -1 to n
	# Cell j corresponds to q[7*(j+1)+v]
	# For j=-1: q[7*0+v] = q[0+v]
	# For j=n:  q[7*(n+1)+v]
	
	movq	$-1, %r10          # j
	movq	%r15, %r11          # pointer to current c value in buffer

.Lc_loop:
	# Compute base address for cell j: q + 7*(j+1)*8 = q + 56*(j+1)
	leaq	1(%r10), %rax
	imulq	$56, %rax
	addq	%r13, %rax         # rax = &q[7*(j+1)]
	
	# Load: rho=q[0], p=q[4], gamma=q[5]
	movsd	0(%rax), %xmm0    # density
	movsd	32(%rax), %xmm1   # pressure
	movsd	40(%rax), %xmm2   # gamma
	
	# Compute max(rho, tiny)
	movsd	%xmm0, %xmm3
	comisd	%xmm15, %xmm0
	jb	.Lc_use_tiny
	movsd	%xmm0, %xmm3
	jmp	.Lc_denom
.Lc_use_tiny:
	movsd	%xmm15, %xmm3
.Lc_denom:
	# c = sqrt(gamma * p / denom)
	mulsd	%xmm1, %xmm2     # gamma * p
	divsd	%xmm3, %xmm2     # (gamma*p) / max(rho,tiny)
	sqrtsd	%xmm2, %xmm2
	movsd	%xmm2, (%r11)
	addq	$8, %r11
	addq	$1, %r10
	cmpq	%r12, %r10
	jle	.Lc_loop

	# Now compute shock for each cell i = 0 to n-1
	movq	$0, %r10

.Lshock_loop:
	# For cell i, we need:
	# p[i-1], p[i], p[i+1]  -> indices i-1, i, i+1
	# c[i-1], c[i], c[i+1]
	# u[i-1], u[i+1]
	
	# pmin = min(p[i-1], p[i], p[i+1])
	# cmin = min(c[i-1], c[i], c[i+1])
	# div = 0.5 * (u[i+1] - u[i-1])
	# grad = |0.5 * (p[i+1] - p[i-1])|
	
	# Cell j has data at q + 56*(j+1)
	# For cell i: base = q + 56*(i+1)
	# p[i] is at offset 32 from cell i base
	# u[i] is at offset 8 from cell i base
	# p[i-1] is at cell i-1: base - 56, p at offset 32 -> base - 56 + 32 = base - 24
	# p[i+1] is at cell i+1: base + 56, p at offset 32 -> base + 56 + 32 = base + 88
	# u[i-1] is at base - 56 + 8 = base - 48
	# u[i+1] is at base + 56 + 8 = base + 64
	
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%r13, %rax         # rax = &q[7*(i+1)] (cell i base)
	
	# Load p[i-1], p[i], p[i+1]
	movsd	-24(%rax), %xmm0  # p[i-1]
	movsd	32(%rax), %xmm1   # p[i]
	movsd	88(%rax), %xmm2   # p[i+1]
	
	# pmin = min(p[i-1], p[i], p[i+1])
	minsd	%xmm1, %xmm0
	minsd	%xmm2, %xmm0
	movsd	%xmm0, %xmm8      # save pmin
	
	# Load c[i-1], c[i], c[i+1] from buffer
	# c[i-1] is at r15 + 8*(i-1+1) = r15 + 8*i
	# c[i] is at r15 + 8*(i+1) = r15 + 8*i + 8
	# c[i+1] is at r15 + 8*(i+2) = r15 + 8*i + 16
	movq	%r10, %rax
	salq	$3, %rax
	addq	%r15, %rax
	movsd	0(%rax), %xmm5    # c[i-1]
	movsd	8(%rax), %xmm6    # c[i]
	movsd	16(%rax), %xmm7   # c[i+1]
	
	# cmin = min(c[i-1], c[i], c[i+1])
	minsd	%xmm6, %xmm5
	minsd	%xmm7, %xmm5
	movsd	%xmm5, %xmm10     # save cmin
	
	# Load u[i-1] and u[i+1]
	# u[i-1] at base - 48, u[i+1] at base + 64
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%r13, %rax
	movsd	-48(%rax), %xmm11  # u[i-1]
	movsd	64(%rax), %xmm12   # u[i+1]
	
	# div = 0.5 * (u[i+1] - u[i-1])
	subsd	%xmm11, %xmm12    # u[i+1] - u[i-1]
	movsd	.Lconst_half, %xmm13
	mulsd	%xmm13, %xmm12    # div = 0.5 * (u[i+1]-u[i-1])
	movsd	%xmm12, %xmm14    # save div
	
	# grad = |0.5 * (p[i+1] - p[i-1])|
	# We already have p[i-1] in... wait, we used xmm0 for pmin. Let me reload.
	movq	%r10, %rax
	imulq	$56, %rax
	addq	%r13, %rax
	movsd	-24(%rax), %xmm15 # p[i-1]
	movsd	88(%rax), %xmm0   # p[i+1]
	
	subsd	%xmm15, %xmm0     # p[i+1] - p[i-1]
	movsd	.Lconst_half, %xmm13
	mulsd	%xmm13, %xmm0     # 0.5 * (p[i+1]-p[i-1])
	# Take absolute value
	movsd	%xmm0, %xmm1
	andpd	.Lconst_pos_mask, %xmm1  # grad = |...|
	
	# Check condition: grad >= 0.5 * pmin AND -(0.1 * cmin) >= div
	# First: grad >= 0.5 * pmin
	movsd	%xmm8, %xmm2      # pmin
	movsd	.Lconst_half, %xmm13
	mulsd	%xmm13, %xmm2     # 0.5 * pmin
	comisd	%xmm2, %xmm1     # grad >= 0.5*pmin?
	jb	.Lshock_set_zero
	
	# Second: -(0.1 * cmin) >= div
	# Compute 0.1 * cmin
	movsd	%xmm10, %xmm2     # cmin
	movsd	.Lconst_tenth, %xmm13
	mulsd	%xmm13, %xmm2     # 0.1 * cmin
	# Negate
	movsd	%xmm2, %xmm3
	andpd	.Lconst_neg_mask, %xmm3  # -(0.1*cmin)
	# Check: -(0.1*cmin) >= div
	comisd	%xmm14, %xmm3    # div <= -(0.1*cmin)?
	jae	.Lshock_set_one
	
.Lshock_set_zero:
	movq	$0, (%r14)
	jmp	.Lshock_next

.Lshock_set_one:
	movq	$1, (%r14)

.Lshock_next:
	addq	$8, %r14
	addq	$1, %r10
	cmpq	%r12, %r10
	jl	.Lshock_loop

	leave
	ret

	.section .rodata
.Lconst_half:
	.quad	0x3FE0000000000000
.Lconst_tenth:
	.quad	0x3FB999999999999A
.Lconst_pos_mask:
	.quad	0x3FF0000000000000
	.quad	0x3FF0000000000000
.Lconst_neg_mask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000

	.size spark_shockdetect, .-spark_shockdetect
