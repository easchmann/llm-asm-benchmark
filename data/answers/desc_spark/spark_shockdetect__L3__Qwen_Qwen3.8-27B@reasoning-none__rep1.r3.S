	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function
	.size spark_shockdetect, .-spark_shockdetect

	.align 16
spark_shockdetect:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	# Save arguments
	mov	%rdi, %r12          # n
	mov	%rsi, %r13          # q
	mov	%rdx, %r14          # shock

	# Reserve stack space: 16 bytes for tiny + 32 bytes for constants = 48
	sub	$48, %rsp

	# Save tiny (xmm0) at rsp+0
	movsd	%xmm0, (%rsp)

	# Store constants:
	# 0.5 = 0x3FE0000000000000
	movq	$0x3FE0000000000000, 16(%rsp)
	# -0.1 = 0xBFB999999999999A
	movq	$0xBFB999999999999A, 24(%rsp)
	# sign mask 0x7FFFFFFFFFFFFFFF
	movq	$0x7FFFFFFFFFFFFFFF, 32(%rsp)
	# 0.1 (absolute value, for potential use, but we use -0.1 directly)
	# Actually we need -0.1 for the comparison, already at 24(%rsp)

	# Main loop
	mov	$0, %r15            # i
	mov	%r12, %rbx          # n

.Lstart:
	cmp	%rbx, %r15
	je	.Lend

	# Compute base address for cell (i-1) in q:
	# Cell i-1 starts at index i in the array (cell -1 is index 0, cell i-1 is index i)
	# Address = q + i * 7 * 8 = q + i * 56
	mov	%r15, %rax
	leaq	(,%rax,8), %rax
	imul	$7, %rax
	add	%r13, %rax          # rax = &q[7*i] = start of cell i-1

	# Load densities: cell i-1 at +0, cell i at +56, cell i+1 at +112
	movsd	(%rax), %xmm0        # dens_im1
	movsd	56(%rax), %xmm1       # dens_i
	movsd	112(%rax), %xmm2      # dens_ip1

	# Load tiny
	movsd	(%rsp), %xmm3       # tiny

	# Compute dens_safe for each cell: max(dens, tiny)
	# For cell i-1
	movsd	%xmm0, %xmm4
	comisd	%xmm3, %xmm0
	jnb	.Ld0ok
	movsd	%xmm3, %xmm4
.Ld0ok:

	# For cell i
	movsd	%xmm1, %xmm5
	comisd	%xmm3, %xmm1
	jnb	.Ld1ok
	movsd	%xmm3, %xmm5
.Ld1ok:

	# For cell i+1
	movsd	%xmm2, %xmm6
	comisd	%xmm3, %xmm2
	jnb	.Ld2ok
	movsd	%xmm3, %xmm6
.Ld2ok:

	# Load gammas: cell i-1 at +40, cell i at +104, cell i+1 at +160
	movsd	40(%rax), %xmm7       # gamma_im1
	movsd	104(%rax), %xmm8      # gamma_i
	movsd	160(%rax), %xmm9      # gamma_ip1

	# Load pressures: cell i-1 at +32, cell i at +96, cell i+1 at +152
	movsd	32(%rax), %xmm10      # p_im1
	movsd	96(%rax), %xmm11      # p_i
	movsd	152(%rax), %xmm12     # p_ip1

	# Compute min pressure among p_im1, p_i, p_ip1
	movsd	%xmm10, %xmm13
	comisd	%xmm11, %xmm10
	jl	.Lm1
	movsd	%xmm11, %xmm13
.Lm1:
	comisd	%xmm12, %xmm13
	jl	.Lm2
	movsd	%xmm12, %xmm13
.Lm2:
	# xmm13 = min_p

	# Condition 1: |p_ip1 - p_im1| / 2 >= 0.5 * min_p
	# |p_ip1 - p_im1| / 2 >= 0.5 * min_p
	# Equivalent to: |p_ip1 - p_im1| >= min_p
	movsd	%xmm12, %xmm14
	subsd	%xmm10, %xmm14        # p_ip1 - p_im1
	# Take absolute value using sign mask
	movsd	32(%rsp), %xmm15
	andpd	%xmm15, %xmm14        # |p_ip1 - p_im1|
	comisd	%xmm13, %xmm14
	jb	.Lfail                   # if |diff| < min_p, fail
	jp	.Lfail                   # if unordered, fail

	# Compute sound speeds: ss = sqrt(gamma * p / dens_safe)
	# For cell i-1
	movsd	%xmm7, %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm4, %xmm0
	sqrtsd	%xmm0, %xmm0          # ss_im1

	# For cell i
	movsd	%xmm8, %xmm1
	mulsd	%xmm11, %xmm1
	divsd	%xmm5, %xmm1
	sqrtsd	%xmm1, %xmm1          # ss_i

	# For cell i+1
	movsd	%xmm9, %xmm2
	mulsd	%xmm12, %xmm2
	divsd	%xmm6, %xmm2
	sqrtsd	%xmm2, %xmm2          # ss_ip1

	# Min sound speed
	movsd	%xmm0, %xmm3
	comisd	%xmm1, %xmm0
	jl	.Ls1
	movsd	%xmm1, %xmm3
.Ls1:
	comisd	%xmm2, %xmm3
	jl	.Ls2
	movsd	%xmm2, %xmm3
.Ls2:
	# xmm3 = min_ss

	# Condition 2: (u_ip1 - u_im1) / 2 <= -0.1 * min_ss
	# Load x-velocities: cell i-1 at +8, cell i+1 at +120
	movsd	8(%rax), %xmm0         # u_im1
	movsd	120(%rax), %xmm1       # u_ip1
	subsd	%xmm0, %xmm1           # u_ip1 - u_im1
	mulsd	16(%rsp), %xmm1        # (u_ip1 - u_im1) * 0.5

	movsd	24(%rsp), %xmm2       # -0.1
	mulsd	%xmm3, %xmm2           # -0.1 * min_ss

	comisd	%xmm2, %xmm1
	jb	.Lpass                   # if (u_ip1-u_im1)/2 < -0.1*min_ss, pass
	je	.Lpass                   # if equal, pass
	jp	.Lfail                   # if unordered, fail

.Lpass:
	movq	$1, (%r14, %r15, 8)
	jmp	.Lnext

.Lfail:
	movq	$0, (%r14, %r15, 8)

.Lnext:
	inc	%r15
	jmp	.Lstart

.Lend:
	add	$48, %rsp               # 16 (tiny) + 32 (constants) = 48
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
