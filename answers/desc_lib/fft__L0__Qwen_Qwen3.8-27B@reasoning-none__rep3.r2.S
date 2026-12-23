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
	pushq	%r10

	# Save arguments
	movq	%rdi, %r12	# n
	movq	%rsi, %r13	# tw
	movq	%rdx, %r14	# x
	movq	%rcx, %r15	# y

	# If n == 1, just copy x to y
	cmpq	$1, %r12
	je	.Ln1

	# Compute bits = log2(n) using tzcnt
	movq	%r12, %rax
	tzcntq	%rax, %rax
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
	testq	$0, %r10
	je	.Lrev_done
	# r = (r << 1) | ((i >> b) & 1)
	shlq	$1, %r11
	movq	%r9, %rax
	andq	$1, %rax
	orq	%rax, %r11
	shrq	$1, %r9
	decq	%r10
	jmp	.Lrev_bit
.Lrev_done:
	# r11 = reversed i
	# Copy x[2*i] and x[2*i+1] to y[2*r11] and y[2*r11+1]
	movq	%r8, %rax
	shlq	$3, %rax		# rax = 8*i (byte offset for first double)
	movsd	(%r14,%rax,1), %xmm0
	movsd	8(%r14,%rax,1), %xmm1
	movq	%r11, %rax
	shlq	$3, %rax		# rax = 8*r11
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
	shrq	$1, %r9		# half = len/2
	movq	%r12, %rax
	movq	%r8, %rcx
	divq	%rcx		# rax = n/len = step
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
	shlq	$3, %rax		# rax = 8 * j * step (byte offset)
	movsd	(%r13,%rax,1), %xmm0		# wr
	movsd	8(%r13,%rax,1), %xmm1		# wi

	# a = y + 2*(s + j), b = y + 2*(s + j + half)
	movq	%r11, %rax
	addq	%r14, %rax		# rax = s + j
	shlq	$3, %rax		# rax = 8*(s+j) (byte offset for a[0])
	movsd	(%r15,%rax,1), %xmm2		# a[0]
	movsd	8(%r15,%rax,1), %xmm3		# a[1]

	movq	%r11, %rcx
	addq	%r14, %rcx
	addq	%r9, %rcx		# rcx = s + j + half
	shlq	$3, %rcx		# rcx = 8*(s+j+half)
	movsd	(%r15,%rcx,1), %xmm4		# b[0]
	movsd	8(%r15,%rcx,1), %xmm5		# b[1]

	# Now compute:
	# tr = wr*b[0] - wi*b[1]
	# ti = wr*b[1] + wi*b[0]

	# xmm0 = wr, xmm1 = wi
	# xmm2 = a[0], xmm3 = a[1]
	# xmm4 = b[0], xmm5 = b[1]

	movsd	%xmm0, %xmm6		# xmm6 = wr
	mulsd	%xmm4, %xmm6		# xmm6 = wr*b[0]

	movsd	%xmm1, %xmm7		# xmm7 = wi
	mulsd	%xmm5, %xmm7		# xmm7 = wi*b[1]

	movsd	%xmm0, %xmm8		# xmm8 = wr
	mulsd	%xmm5, %xmm8		# xmm8 = wr*b[1]

	movsd	%xmm1, %xmm9		# xmm9 = wi
	mulsd	%xmm4, %xmm9		# xmm9 = wi*b[0]

	subsd	%xmm7, %xmm6		# xmm6 = tr = wr*b[0] - wi*b[1]
	addsd	%xmm9, %xmm8		# xmm8 = ti = wr*b[1] + wi*b[0]

	# Now update a and b:
	# b[0] = a[0] - tr
	# b[1] = a[1] - ti
	# a[0] = a[0] + tr
	# a[1] = a[1] + ti

	# b[0] = a[0] - tr
	subsd	%xmm6, %xmm2		# xmm2 = a[0] - tr = new b[0]
	movsd	%xmm2, (%r15,%rcx,1)		# store new b[0]

	# b[1] = a[1] - ti
	subsd	%xmm8, %xmm3		# xmm3 = a[1] - ti = new b[1]
	movsd	%xmm3, 8(%r15,%rcx,1)		# store new b[1]

	# a[0] = original a[0] + tr
	# We need the original a[0], which was in xmm2 before we overwrote it.
	# Let me re-read a[0] from memory to get the original value.
	movsd	(%r15,%rax,1), %xmm2		# reload a[0]
	addsd	%xmm6, %xmm2		# xmm2 = a[0] + tr
	movsd	%xmm2, (%r15,%rax,1)		# store new a[0]

	# a[1] = original a[1] + ti
	movsd	8(%r15,%rax,1), %xmm3		# reload a[1]
	addsd	%xmm8, %xmm3		# xmm3 = a[1] + ti
	movsd	%xmm3, 8(%r15,%rax,1)		# store new a[1]

	incq	%r14
	jmp	.Lj_loop
.Lj_done:
	addq	%r8, %r11		# s += len
	jmp	.Ls_loop
.Ls_done:
	shlq	$1, %r8		# len *= 2
	jmp	.Lstage_loop
.Lfft_done:

.Ln1:
	# n==1: y[0]=x[0], y[1]=x[1]
	movsd	(%r14), %xmm0
	movsd	8(%r14), %xmm1
	movsd	%xmm0, (%r15)
	movsd	%xmm1, 8(%r15)

.Lfn_end:
	addq	%rbp, %rsp
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size fft, .-fft

	.section .note.GNU-stack,"",@progbits
