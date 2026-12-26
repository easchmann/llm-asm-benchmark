# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 Cooley-Tukey FFT (decimation in time).  The input is
# scattered into y while it is read, in bit-reversed order, so that every
# butterfly works on contiguous blocks; the result in y is in natural order.
#
#   x, y : n complex numbers, interleaved (re,im)
#   tw   : n/2 complex numbers, tw[m] = exp(-2*pi*i*m/n), interleaved
#   n    : power of two, n >= 1
#
# Register map:
#   r8  = n           r12 = tw        r13 = x            r14 = y
#   r15 = half (m/2)  rbx = 16*half   rbp = half/2       r9  = step = n/m
#   r10 = 16*step     r11 = # blocks  rax = u pointer    rdx = v pointer
#   rsi = twiddle 0   rdi = twiddle 1 rcx = j counter    ymm8 = sign mask

	.text
	.globl	fft
	.type	fft, @function
	.p2align	4
fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		# n
	movq	%rsi, %r12		# tw
	movq	%rdx, %r13		# x
	movq	%rcx, %r14		# y

	vmovupd	.Lsgn(%rip), %ymm8	# [0,-0.0,0,-0.0] sign mask

	#
	# ---- copy of x into y in bit reversed order: y[rev(i)] = x[i] ----
	#
	xorl	%r9d, %r9d		# j = rev(i)
	xorl	%r15d, %r15d		# i = 0
.Lcopy:
	cmpq	%r8, %r15
	jae	.Lcopy_done

	leaq	(%r13,%r15,8), %rax
	leaq	(%rax,%r15,8), %rax	# &x[i]
	vmovupd	(%rax), %xmm0		# x[i]
	leaq	(%r14,%r9,8), %rdx
	leaq	(%rdx,%r9,8), %rdx	# &y[rev(i)]
	vmovupd	%xmm0, (%rdx)

	incq	%r15
	cmpq	%r8, %r15
	jae	.Lcopy_done

	# j = rev(i)  after i has been incremented (reverse binary counter)
	movq	%r8, %rax
	shrq	%rax			# bit = n/2
.Lrev:
	testq	%rax, %r9
	jz	.Lrev_done
	xorq	%rax, %r9
	shrq	%rax
	jmp	.Lrev
.Lrev_done:
	xorq	%rax, %r9
	jmp	.Lcopy
.Lcopy_done:

	cmpq	$1, %r8			# n == 1: nothing else to do
	jbe	.Ldone

	#
	# ---- first stage, m = 2 : (c0,c1) -> (c0+c1, c0-c1)  (w = 1) ----
	#
	movq	%r8, %rcx
	shrq	%rcx			# n/2 pairs
	movq	%r14, %rax
.Lm2:
	vmovupd	(%rax), %ymm0		# c0 | c1
	vperm2f128 $0x01, %ymm0, %ymm0, %ymm1	# c1 | c0
	vaddpd	%ymm1, %ymm0, %ymm2	# c0+c1 | c1+c0
	vsubpd	%ymm1, %ymm0, %ymm3	# c0-c1 | c1-c0
	vperm2f128 $0x20, %ymm3, %ymm2, %ymm4	# c0+c1 | c0-c1
	vmovupd	%ymm4, (%rax)
	addq	$32, %rax
	decq	%rcx
	jnz	.Lm2

	#
	# ---- remaining stages: m = 4, 8, ..., n ----
	#
	# half = m/2, step = n/(2*half), #blocks = step, jiter = half/2
	#
	movq	$1, %r15		# half = 1
	movq	%r8, %r9
	shrq	%r9			# step = n/2
.Lstage:
	shlq	%r15			# half *= 2
	shrq	%r9			# step /= 2
	cmpq	%r8, %r15		# run while half < n  (i.e. half <= n/2)
	jae	.Ldone

	movq	%r15, %rbx
	shlq	$4, %rbx		# rbx = 16*half
	movq	%rbx, %rbp
	shrq	$5, %rbp		# rbp = half/2 (steps of 2 butterflies)
	movq	%r9, %r10
	shlq	$4, %r10		# r10 = 16*step
	movq	%r9, %r11		# r11 = step blocks
	movq	%r14, %rax		# u pointer = block start

.Lblock:
	leaq	(%rax,%rbx), %rdx	# v pointer = u pointer + half
	movq	%r12, %rsi		# twiddle base of this block
	leaq	(%rsi,%r10), %rdi	# second twiddle (index step)
	movq	%rbp, %rcx		# j counter
	cmpq	$16, %r10		# step == 1 -> twiddles are adjacent
	je	.Lcont

	# strided twiddles: two 128-bit loads built into one ymm
.Linn_s:
	vmovupd	(%rax), %ymm0		# u_j | u_j+1
	vmovupd	(%rdx), %ymm1		# v_j | v_j+1
	vmovupd	(%rsi), %xmm2
	vinsertf128 $1, (%rdi), %ymm2, %ymm2	# w_j | w_j+1
	vpermilpd $5, %ymm2, %ymm3	# swap re/im within each complex
	vxorpd	%ymm8, %ymm3, %ymm3	# -swap
	vmulpd	%ymm2, %ymm1, %ymm4	# vr*wr | vi*wi
	vmulpd	%ymm3, %ymm1, %ymm5	# vr*wi | -vi*wr
	vhsubpd	%ymm5, %ymm4, %ymm6	# v*w = re | im
	vaddpd	%ymm6, %ymm0, %ymm7	# u + v*w
	vsubpd	%ymm6, %ymm0, %ymm2	# u - v*w
	vmovupd	%ymm7, (%rax)
	vmovupd	%ymm2, (%rdx)
	leaq	(%rsi,%r10,2), %rsi
	leaq	(%rdi,%r10,2), %rdi
	addq	$32, %rax
	addq	$32, %rdx
	decq	%rcx
	jnz	.Linn_s
	jmp	.Lnext

	# contiguous twiddles: one 256-bit load
.Lcont:
.Linn_c:
	vmovupd	(%rax), %ymm0		# u_j | u_j+1
	vmovupd	(%rdx), %ymm1		# v_j | v_j+1
	vmovupd	(%rsi), %ymm2		# w_j | w_j+1
	vpermilpd $5, %ymm2, %ymm3	# swap re/im
	vxorpd	%ymm8, %ymm3, %ymm3	# -swap
	vmulpd	%ymm2, %ymm1, %ymm4	# vr*wr | vi*wi
	vmulpd	%ymm3, %ymm1, %ymm5	# vr*wi | -vi*wr
	vhsubpd	%ymm5, %ymm4, %ymm6	# v*w = re | im
	vaddpd	%ymm6, %ymm0, %ymm7	# u + v*w
	vsubpd	%ymm6, %ymm0, %ymm2	# u - v*w
	vmovupd	%ymm7, (%rax)
	vmovupd	%ymm2, (%rdx)
	addq	$32, %rsi
	addq	$32, %rax
	addq	$32, %rdx
	decq	%rcx
	jnz	.Linn_c

.Lnext:
	addq	%rbx, %rax		# next block (m = 2*half complex)
	decq	%r11
	jnz	.Lblock
	jmp	.Lstage

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	fft, .-fft

	.section	.rodata
	.p2align	5
.Lsgn:
	.quad	0x0000000000000000
	.quad	0x8000000000000000
	.quad	0x0000000000000000
	.quad	0x8000000000000000

	.section	.note.GNU-stack,"",@progbits
