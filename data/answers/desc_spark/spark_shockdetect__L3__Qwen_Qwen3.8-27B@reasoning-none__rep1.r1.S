	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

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
	# xmm0 holds tiny, save it
	sub	$16, %rsp
	movq	%xmm0, (%rsp)      # save tiny on stack (16-byte aligned)

	# Constants
	movsd	$0.5, -8(%rbp)     # 0.5
	movsd	$-0.1, -16(%rbp)   # -0.1
	# Sign mask: 0x7FFFFFFFFFFFFFFF
	movq	$0x7FFFFFFFFFFFFFFF, -24(%rbp)

	mov	$0, %r15            # i
	mov	%r12, %rbx          # n

.Lstart:
	cmp	%rbx, %r15
	je	.Lend

	# Compute base address for cell (i-1) in q: q + 7*i
	# Cell i-1 starts at index i in the array (since cell -1 is index 0, cell i-1 is index i)
	# So address = q + i * 7 * 8 = q + i * 56
	mov	%r15, %rax
	leaq	(,%rax,8), %rax
	imul	$7, %rax
	add	%r13, %rax          # rax = &q[7*i] = start of cell i-1

	# Cell i-1: offset 0
	# Cell i:   offset 56 (7*8)
	# Cell i+1: offset 112 (14*8)

	# Load densities: cell i-1 at +0, cell i at +56, cell i+1 at +112
	movsd	(%rax), %xmm0        # dens_im1
	movsd	56(%rax), %xmm1       # dens_i
	movsd	112(%rax), %xmm2      # dens_ip1

	# Load tiny
	movsd	(%rsp), %xmm3       # tiny

	# Compute dens_safe for each cell
	mov	%xmm0, %xmm4
	comisd	%xmm3, %xmm0
	jnb	.Ld0ok
	mov	%xmm3, %xmm4
.Ld0ok:

	mov	%xmm1, %xmm5
	comisd	%xmm3, %xmm1
	jnb	.Ld1ok
	mov	%xmm3, %xmm5
.Ld1ok:

	mov	%xmm2, %xmm6
	comisd	%xmm3, %xmm2
	jnb	.Ld2ok
	mov	%xmm3, %xmm6
.Ld2ok:

	# Load gammas: cell i-1 at +40, cell i at +104, cell i+1 at +160
	movsd	40(%rax), %xmm7       # gamma_im1
	movsd	104(%rax), %xmm8      # gamma_i
	movsd	160(%rax), %xmm9      # gamma_ip1

	# Load pressures: cell i-1 at +32, cell i at +96, cell i+1 at +152
	movsd	32(%rax), %xmm10      # p_im1
	movsd	96(%rax), %xmm11      # p_i
	movsd	152(%rax), %xmm12     # p_ip1

	# Compute min pressure
	mov	%xmm10, %xmm13
	comisd	%xmm11, %xmm10
	jl	.Lm1
	mov	%xmm11, %xmm13
.Lm1:
	comisd	%xmm12, %xmm13
	jl	.Lm2
	mov	%xmm12, %xmm13
.Lm2:
	# xmm13 = min_p

	# Condition 1: |p_ip1 - p_im1| / 2 >= 0.5 * min_p
	subsd	%xmm10, %xmm12        # p_ip1 - p_im1
	# Take absolute value using sign mask
	movq	-24(%rbp), %xmm14
	andpd	%xmm14, %xmm12        # clear sign bit -> abs
	mulsd	-8(%rbp), %xmm12      # |diff| * 0.5

	mov	%xmm13, %xmm15
	mulsd	-8(%rbp), %xmm15      # min_p * 0.5

	comisd	%xmm15, %xmm12
	jb	.Lfail                   # if |diff|*0.5 < min_p*0.5, fail
	jp	.Lfail                   # if unordered, fail

	# Compute sound speeds: ss = sqrt(gamma * p / dens_safe)
	mov	%xmm7, %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm4, %xmm0
	sqrtsd	%xmm0, %xmm0          # ss_im1

	mov	%xmm8, %xmm1
	mulsd	%xmm11, %xmm1
	divsd	%xmm5, %xmm1
	sqrtsd	%xmm1, %xmm1          # ss_i

	mov	%xmm9, %xmm2
	mulsd	%xmm12, %xmm2
	divsd	%xmm6, %xmm2
	sqrtsd	%xmm2, %xmm2          # ss_ip1

	# Min sound speed
	mov	%xmm0, %xmm3
	comisd	%xmm1, %xmm0
	jl	.Ls1
	mov	%xmm1, %xmm3
.Ls1:
	comisd	%xmm2, %xmm3
	jl	.Ls2
	mov	%xmm2, %xmm3
.Ls2:
	# xmm3 = min_ss

	# Condition 2: (u_ip1 - u_im1) / 2 <= -0.1 * min_ss
	movsd	8(%rax), %xmm0         # u_im1
	movsd	120(%rax), %xmm1       # u_ip1
	subsd	%xmm0, %xmm1           # u_ip1 - u_im1
	mulsd	-8(%rbp), %xmm1        # (u_ip1 - u_im1) / 2

	movsd	-16(%rbp), %xmm2       # -0.1
	mulsd	%xmm3, %xmm2           # -0.1 * min_ss

	comisd	%xmm2, %xmm1
	jbe	.Lpass                   # if (u_ip1-u_im1)/2 <= -0.1*min_ss, pass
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
	add	$16, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
