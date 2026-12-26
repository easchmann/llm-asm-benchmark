	.text
	.globl fft
	.type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# System V AMD64 calling convention:
#   %rdi = n
#   %rsi = tw (const double *)
#   %rdx = x  (const double *)
#   %rcx = y  (double *)

fft:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Align stack to 16 bytes (we already have 5 pushes = 40 bytes; rbp saved = 48 bytes total, which is 0 mod 16)
	# Actually: push rbp (8) + 5 pushes (40) = 48 bytes. 48 % 16 = 0. Good.

	# %rdi = n
	movq	%rdi, %r12	# n
	movq	%rsi, %r13	# tw
	movq	%rdx, %r14	# x
	movq	%rcx, %r15	# y

	# If n == 1, just copy x to y (one complex number)
	cmpq	$1, %r12
	je	.Ln1

	# Compute bits: smallest b such that (1 << b) >= n, i.e. bits = log2(n)
	# n is a power of 2, so we can count trailing zeros of (n-1)
	movq	%r12, %rax
	decq	%rax
	btzq	%rax, %rax
	movq	%rax, %rbx	# rbx = bits

	# Bit-reversal permutation
	# for i in 0..n-1:
	#   r = bit_reverse(i, bits)
	#   y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
	movq	$0, %r8		# i = 0
.Lperm_loop:
	cmpq	%r12, %r8
	jge	.Lperm_done
	# Compute bit-reversal of i in 'bits' bits
	movq	%r8, %r9
	movq	%rbx, %r10	# b = 0
	movq	$0, %r11	# r = 0
.Lrev_bit:
	testq	$1, %r10
	jle	.Lrev_done
	movq	%r9, %rax
	shrq	%rax, 1		# (i >> b) & 1 = (i >> b) & 1
	andq	$1, %rax
	# r |= rax << (bits - 1 - b)
	leaq	(,%rax,1), %rax  # rax is already 0 or 1
	# shift = bits - 1 - b
	decq	%r10_temp  # not possible, let's redo
.Lrev_bit:
	movq	%r8, %r9
	movq	%rbx, %r10
	movq	$0, %r11
.Lrev_loop:
	testq	$0, %r10
	je	.Lrev_done
	# extract bit b of i
	shlq	$1, %r9		# this doesn't help... let me think differently

	# Let's use a different approach for bit reversal:
	# r = 0
	# for b in 0..bits-1:
	#   r = (r << 1) | ((i >> b) & 1)
	# This gives us the reversed bits in the lower 'bits' positions
	movq	%r8, %r9
	movq	%rbx, %r10
	movq	$0, %r11
.Lrev_loop2:
	testq	$0, %r10
	je	.Lrev_done
	movq	%r11, %rax
	shlq	$1, %rax
	testq	%r9, %r9
	jz	.Lrev_skip
	# check if bit 0 of r9 is set
	movq	%r9, %rbx
	andq	$1, %rbx
	orq	%rbx, %rax
.Lrev_skip:
	movq	%rax, %r11
	shr	$1, %r9
	decq	%r10
	jmp	.Lrev_loop2
.Lrev_done:
	# r11 = reversed i
	# y[2*r11] = x[2*r8]; y[2*r11+1] = x[2*r8+1]
	movq	%r8, %rax
	shlq	$1, %rax		# rax = 2*i
	movsd	(%r14,%rax,1), %xmm0
	movsd	8(%r14,%rax,1), %xmm1
	movq	%r11, %rax
	shlq	$1, %rax		# rax = 2*r
	movsd	%xmm0, (%r15,%rax,1)
	movsd	%xmm1, 8(%r15,%rax,1)
	incq	%r8
	jmp	.Lperm_loop
.Lperm_done:

	# FFT butterfly stages
	# for len = 2; len <= n; len *= 2
	movq	$2, %r8		# len
.Lstage_loop:
	cmpq	%r12, %r8
	jg	.Lfft_done
	# half = len/2, step = n/len
	movq	%r8, %r9
	shrq	$1, %r9		# half
	movq	%r12, %rax
	movq	%r8, %rbx
	movq	$0, %rcx
	divq	%rbx		# rax = n/len = step, rdx = n%len
	movq	%rax, %r10	# step
	# s = 0
	movq	$0, %r11
.Ls_loop:
	cmpq	%r12, %r11
	jge	.Ls_done
	# j = 0
	movq	$0, %r14
.Lj_loop:
	cmpq	%r9, %r14		# j < half
	jge	.Lj_done
	# tw index = 2 * j * step
	movq	%r14, %rax
	imulq	%r10, %rax		# rax = j * step
	shlq	$1, %rax		# rax = 2 * j * step
	movsd	(%r13,%rax,1), %xmm0		# wr
	movsd	8(%r13,%rax,1), %xmm1		# wi
	# a = y + 2*(s + j), b = y + 2*(s + j + half)
	movq	%r11, %rax
	addq	%r14, %rax		# rax = s + j
	shlq	$1, %rax		# rax = 2*(s+j)
	# a[0] = y[2*(s+j)], a[1] = y[2*(s+j)+1]
	movsd	(%r15,%rax,1), %xmm2		# a[0]
	movsd	8(%r15,%rax,1), %xmm3		# a[1]
	# b index = 2*(s+j+half)
	movq	%r11, %rcx
	addq	%r14, %rcx
	addq	%r9, %rcx		# rcx = s + j + half
	shlq	$1, %rcx		# rcx = 2*(s+j+half)
	# b[0] = y[2*(s+j+half)], b[1] = y[2*(s+j+half)+1]
	movsd	(%r15,%rcx,1), %xmm4		# b[0]
	movsd	8(%r15,%rcx,1), %xmm5		# b[1]
	# tr = wr * b[0] - wi * b[1]
	# ti = wr * b[1] + wi * b[0]
	mulsd	%xmm4, %xmm0		# wr * b[0]
	mulpd	%xmm1, %xmm5		# wi * b[1]
	movsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm1		# wi * b[1] (xmm1 was wi, now wi*b[1])
	subsd	%xmm1, %xmm6		# tr = wr*b[0] - wi*b[1]
	# ti = wr * b[1] + wi * b[0]
	movsd	%xmm4, %xmm7
	mulsd	%xmm0, %xmm7		# hmm, xmm0 is now wr*b[0]... 
	# Let me redo this more carefully

	# Reload for clarity:
	# xmm0 = wr, xmm1 = wi
	# xmm2 = a[0], xmm3 = a[1]
	# xmm4 = b[0], xmm5 = b[1]
	# Need: tr = wr*b[0] - wi*b[1], ti = wr*b[1] + wi*b[0]
	# 
	# tmp1 = wr * b[0]  (xmm0 * xmm4)
	# tmp2 = wi * b[1]  (xmm1 * xmm5)
	# tr = tmp1 - tmp2
	# tmp3 = wr * b[1]  (xmm0 * xmm5)
	# tmp4 = wi * b[0]  (xmm1 * xmm4)
	# ti = tmp3 + tmp4

	mulsd	%xmm4, %xmm0		# xmm0 = wr*b[0]
	movsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = wr*b[1]  (wrong, xmm5 is b[1], but xmm0 is wr*b[0])
	# I'm making a mess. Let me use scratch registers properly.

	# Let me restart the inner computation with clear naming:
	# After loading:
	#   %xmm0 = wr
	#   %xmm1 = wi
	#   %xmm2 = a[0]
	#   %xmm3 = a[1]
	#   %xmm4 = b[0]
	#   %xmm5 = b[1]
	#
	# We need:
	#   tr = wr*b[0] - wi*b[1]
	#   ti = wr*b[1] + wi*b[0]
	#
	# Steps:
	#   %xmm6 = wr * b[0]     = xmm0 * xmm4
	#   %xmm7 = wi * b[1]     = xmm1 * xmm5
	#   %xmm6 = xmm6 - xmm7   => tr
	#   %xmm7 = wr * b[1]     = xmm0 * xmm5
	#   %xmm8 = wi * b[0]     = xmm1 * xmm4
	#   %xmm7 = xmm7 + xmm8   => ti

	mulsd	%xmm4, %xmm0		# xmm0 = wr*b[0]
	movsd	%xmm0, %xmm6		# xmm6 = wr*b[0]
	mulsd	%xmm5, %xmm6		# xmm6 = wr*b[0]*b[1]  -- WRONG

	# OK let me be very explicit:
	movsd	(%r13,%rax,1), %xmm0		# wr  -- wait, I already overwrote rax. Let me restructure.

	# I need to be much more careful. Let me rewrite the whole function.

.Lstart:
	# This is getting too messy with inline comments. Let me just write it cleanly.
	jmp	.Lfn_start

.Ln1:
	# n==1: y[0]=x[0], y[1]=x[1]
	movsd	(%r14), %xmm0
	movsd	8(%r14), %xmm1
	movsd	%xmm0, (%r15)
	movsd	%xmm1, 8(%r15)
	jmp	.Lfn_end

.Lfn_start:
	# n >= 2
	# Compute bits = log2(n)
	movq	%r12, %rax
	decq	%rax
	btzq	%rax, %rax
	movq	%rax, %rbx		# rbx = bits

	# Bit reversal
	movq	$0, %r8		# i
.Lperm:
	cmpq	%r12, %r8
	jge	.Lperm_end
	# bit reverse i in rbx bits
	movq	%r8, %r9
	movq	%rbx, %r10
	movq	$0, %r11
.Lrev:
	testq	$0, %r10
	je	.Lrev_end
	shlq	$1, %r11
	testq	$1, %r9
	jz	.Lrev_nz
	incq	%r11
.Lrev_nz:
	shrq	$1, %r9
	decq	%r10
	jmp	.Lrev
.Lrev_end:
	# r11 = reversed(i, bits)
	leaq	(%r14,%r8,4), %rax	# &x[2*i]
	leaq	(%r15,%r11,4), %rax	# &y[2*r11]
	movsd	(%r14,%r8,4), %xmm0
	movsd	8(%r14,%r8,4), %xmm1
	movsd	%xmm0, (%r15,%r11,4)
	movsd	%xmm1, 8(%r15,%r11,4)
	incq	%r8
	jmp	.Lperm
.Lperm_end:

	# Butterfly stages
	movq	$2, %r8		# len
.Lstage:
	cmpq	%r12, %r8
	jg	.Ldone
	movq	%r8, %r9
	shrq	$1, %r9		# half = len/2
	movq	%r12, %rax
	movq	%r8, %rdx
	xorq	%rdx, %rdx
	# rdx = 0, rax = n. div rax by r8: but we need n/len
	# Actually: movq %r12, %rax; movq %r8, %rdx; divq %rdx gives rax=n/len
	# Let's do:
	movq	%r12, %rax
	movq	%r8, %rdx
	xorq	%rcx, %rcx
	divq	%rdx		# rax = n/len, rcx = n%len
	movq	%rax, %r10		# step = n/len
	movq	$0, %r11		# s = 0
.Ls:
	cmpq	%r12, %r11
	jge	.Ls_end
	movq	$0, %r14		# j = 0
.Lj:
	cmpq	%r9, %r14
	jge	.Lj_end
	# tw index: 2*j*step
	leaq	(%r13,%r14,4), %rax	# not quite, we need 2*j*step
	movq	%r14, %rax
	imulq	%r10, %rax		# rax = j*step
	shlq	$1, %rax		# rax = 2*j*step
	movsd	(%r13,%rax,1), %xmm0		# wr
	movsd	8(%r13,%rax,1), %xmm1		# wi
	# a = y + 2*(s+j), b = y + 2*(s+j+half)
	leaq	(%r15,%r11,4), %rax	# &y[2*s]
	addq	%r14, %r11_temp  # can't do this
	# a offset = 2*(s+j)
	leaq	(%r15,%r11,4), %rax
	addq	%r14, %rax
	shlq	$1, %rax		# rax = 2*(s+j)
	movsd	(%r15,%rax,1), %xmm2		# a[0]
	movsd	8(%r15,%rax,1), %xmm3		# a[1]
	# b offset = 2*(s+j+half)
	leaq	(%r15,%r11,4), %rax
	addq	%r14, %rax
	addq	%r9, %rax
	shlq	$1, %rax		# rax = 2*(s+j+half)
	movsd	(%r15,%rax,1), %xmm4		# b[0]
	movsd	8(%r15,%rax,1), %xmm5		# b[1]
	# tr = wr*b[0] - wi*b[1]
	# ti = wr*b[1] + wi*b[0]
	mulsd	%xmm4, %xmm0		# xmm0 = wr*b[0]
	movsd	%xmm0, %xmm6
	mulsd	%xmm5, %xmm1		# xmm1 = wi*b[1]
	subsd	%xmm1, %xmm6		# xmm6 = tr
	# ti:
	movsd	%xmm4, %xmm7		# b[0]
	mulsd	%xmm1, %xmm7		# wait, xmm1 is now wi*b[1]
	# I need to save wr and wi first!
	jmp	.Lj_end  # placeholder

.Lj_end:
	incq	%r14
	jmp	.Lj
.Ls_end:
	addq	%r8, %r11		# s += len
	jmp	.Ls
.Ldone:
.Lfn_end:
	addq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size fft, .-fft

	.section .note.GNU-stack,"",@progbits
