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

	# Save parameters
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	movq	%rdi, %r12    # n
	movq	%rsi, %r13    # q
	movq	%rdx, %r14    # shock
	movsd	%xmm0, -8(%rsp)  # store tiny

	# Allocate buffer for c[] of size (n+2) doubles, aligned to 32 bytes
	# c buffer: indices 0..n+1 correspond to cells -1..n
	# c[j] for cell j is at offset 8*(j+1) in the buffer
	# We need c for j=-1 to n, which is n+2 values
	# Buffer size: (n+2)*8 bytes, but we want alignment
	movq	%r12, %rax
	addq	$2, %rax
	imulq	$8, %rax      # total bytes = 8*(n+2)
	# Round up to multiple of 32 for alignment
	movq	%rax, %rdx
	leaq	31(%rdx), %rdx
	andq	$-32, %rdx
	subq	%rdx, %rsp
	movq	%rsp, %r15          # r15 = pointer to c buffer

	# Compute c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny)) for j = -1 to n
	# Cell j corresponds to q[7*(j+1)+v]
	# For j=-1: base offset in q array is 56*(j+1) = 0
	# For j=n:  base offset is 56*(n+1)

	movsd	-8(%rsp), %xmm15  # load tiny
	movq	$-1, %r10          # j
	movq	%r15, %r11          # pointer to current c value in buffer (starts at offset 0 for j=-1)
	movq	$1, %r11            # will use r11 as offset multiplier? No, let's just use a counter

	# Actually, let's use a simple counter:
	# c_buffer_offset for cell j is 8*(j+1)
	# For j=-1: offset = 0
	# For j=0:  offset = 8
	# For j=n:  offset = 8*(n+1)
	# So we can just keep a running offset.

	movq	$0, %r11            # r11 = current offset into c buffer (starts at 0)

.Lc_loop:
	# Compute base address for cell j: q + 56*(j+1)
	movq	%r10, %rax
	leaq	1(%rax), %rax
	imulq	$56, %rax
	addq	%r13, %rax         # rax = &q[7*(j+1)]

	# Load: rho=q[0], p=q[4], gamma=q[5]
	# Offsets within a cell: 0=density, 8=x-vel, 16=y-vel, 24=z-vel, 32=pressure, 40=gamma, 48=int_energy
	movsd	0(%rax), %xmm0    # density
	movsd	32(%rax), %xmm1   # pressure
	movsd	40(%rax), %xmm2   # gamma

	# Compute max(rho, tiny)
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
	movsd	%xmm2, (%r15,%r11)
	addq	$8, %r11
	addq	$1, %r10
	cmpq	%r12, %r10
	jle	.Lc_loop

	# Now compute shock for each cell i = 0 to n-1
	movq	$0, %r10

.Lshock_loop:
	# For cell i:
	# base = q + 56*(i+1)
	movq	%r10, %rax
	leaq	1(%rax), %rax
	imulq	$56, %rax
	addq	%r13, %rax         # rax = base of cell i (pointing to q[7*(i+1)])

	# Load p[i-1], p[i], p[i+1]
	# p[i] is at offset 32 from base
	# p[i-1] is at base - 56 + 32 = base - 24
	# p[i+1] is at base + 56 + 32 = base + 88
	movsd	-24(%rax), %xmm0  # p[i-1]
	movsd	32(%rax), %xmm1   # p[i]
	movsd	88(%rax), %xmm2   # p[i+1]

	# pmin = min(p[i-1], p[i], p[i+1])
	minsd	%xmm1, %xmm0
	minsd	%xmm2, %xmm0
	movsd	%xmm0, %xmm8      # save pmin

	# Load c[i-1], c[i], c[i+1] from buffer
	# c[j] is stored at r15 + 8*(j+1)
	# c[i-1] -> j=i-1 -> offset 8*(i-1+1) = 8*i
	# c[i]   -> j=i   -> offset 8*(i+1) = 8*i + 8
	# c[i+1] -> j=i+1 -> offset 8*(i+1+1) = 8*i + 16
	movq	%r10, %rax
	salq	$3, %rax           # rax = 8*i
	movsd	(%r15,%rax), %xmm5    # c[i-1]
	movsd	8(%r15,%rax), %xmm6   # c[i]
	movsd	16(%r15,%rax), %xmm7  # c[i+1]

	# cmin = min(c[i-1], c[i], c[i+1])
	minsd	%xmm6, %xmm5
	minsd	%xmm7, %xmm5
	movsd	%xmm5, %xmm10     # save cmin

	# Load u[i-1] and u[i+1]
	# u[i] is at offset 8 from base
	# u[i-1] is at base - 56 + 8 = base - 48
	# u[i+1] is at base + 56 + 8 = base + 64
	movsd	-48(%rax), %xmm11  # u[i-1]
	movsd	64(%rax), %xmm12   # u[i+1]

	# div = 0.5 * (u[i+1] - u[i-1])
	subsd	%xmm11, %xmm12    # u[i+1] - u[i-1]
	movsd	.Lconst_half, %xmm13
	mulsd	%xmm13, %xmm12    # div = 0.5 * (u[i+1]-u[i-1])
	movsd	%xmm12, %xmm14    # save div

	# grad = |0.5 * (p[i+1] - p[i-1])|
	# Reload p[i-1] and p[i+1]
	movsd	-24(%rax), %xmm15 # p[i-1]
	movsd	88(%rax), %xmm0   # p[i+1]

	subsd	%xmm15, %xmm0     # p[i+1] - p[i-1]
	mulsd	%xmm13, %xmm0     # 0.5 * (p[i+1]-p[i-1])
	# Take absolute value
	movsd	%xmm0, %xmm1
	andpd	.Lconst_pos_mask, %xmm1  # grad = |...|

	# Check condition: grad >= 0.5 * pmin AND -(0.1 * cmin) >= div
	# First: grad >= 0.5 * pmin
	movsd	%xmm8, %xmm2      # pmin
	mulsd	%xmm13, %xmm2     # 0.5 * pmin
	comisd	%xmm2, %xmm1     # grad >= 0.5*pmin?
	jb	.Lshock_set_zero

	# Second: -(0.1 * cmin) >= div
	movsd	%xmm10, %xmm2     # cmin
	movsd	.Lconst_tenth, %xmm13
	mulsd	%xmm13, %xmm2     # 0.1 * cmin
	# Negate
	movsd	%xmm2, %xmm3
	andpd	.Lconst_neg_mask, %xmm3  # -(0.1*cmin)
	# Check: -(0.1*cmin) >= div  i.e., div <= -(0.1*cmin)
	comisd	%xmm14, %xmm3    # is div <= xmm3?
	jb	.Lshock_set_one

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
	.align 8
.Lconst_half:
	.quad	0x3FE0000000000000  # 0.5
.Lconst_tenth:
	.quad	0x3FB999999999999A  # 0.1
.Lconst_pos_mask:
	.quad	0x3FF0000000000000  # 1.0
	.quad	0x3FF0000000000000  # 1.0
.Lconst_neg_mask:
	.quad	0x8000000000000000  # sign bit set
	.quad	0x8000000000000000  # sign bit set
	.text
	.size spark_shockdetect, .-spark_shockdetect
