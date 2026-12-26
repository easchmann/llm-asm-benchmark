# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 decimation-in-time FFT.
#   rdi = n (complex elements), rsi = tw, rdx = x, rcx = y
# Step 1: copy x into y in bit-reversed order.
# Step 2: for len = 2,4,...,n perform in-place butterflies on y.
#         Twiddle for index k in a block of length len is
#         tw[k * (n/len)] (stride = n/len).
#
# Register use (scratch only, besides rbx/rbp which are saved):
#   r8  = len (or bit-reversed counter)
#   r9  = half in bytes (or loop counter i)
#   r10 = stride in complex units (or bit mask)
#   r11 = block start s (complex index)
#   r12 = k
#   rbx = byte offset of p = s+k
#   rbp = byte offset of q = p+half
#   rax = temporary

	.text
	.globl fft
	.type fft, @function

fft:
	pushq	%rbx
	pushq	%rbp

	# ---- Step 1: bit-reversed copy x -> y ----
	xorl	%r8d, %r8d		# r8 = reversed index r
	xorl	%r9d, %r9d		# r9 = i
.Lbr_loop:
	cmpq	%rdi, %r9
	jae	.Lbr_done
	movq	%r9, %rax
	shlq	$4, %rax
	movupd	(%rdx, %rax), %xmm0	# x[i]
	movq	%r8, %rax
	shlq	$4, %rax
	movupd	%xmm0, (%rcx, %rax)	# y[r] = x[i]

	# advance r as a bit-reversed counter
	movq	%rdi, %r10
	shrq	$1, %r10		# bit = n >> 1
.Lbr_inc:
	movq	%r8, %rax
	andq	%r10, %rax
	jz	.Lbr_inc_done
	xorq	%r10, %r8
	shrq	$1, %r10
	jmp	.Lbr_inc
.Lbr_inc_done:
	orq	%r10, %r8

	incq	%r9
	jmp	.Lbr_loop
.Lbr_done:

	# ---- Step 2: butterfly stages, in place on y ----
	movq	$2, %r8			# len = 2
	movq	%rdi, %r10
	shrq	$1, %r10		# stride = n / 2
.Lstage_loop:
	cmpq	%rdi, %r8
	ja	.Ldone			# len > n -> finished

	movq	%r8, %r9
	shrq	$1, %r9
	shlq	$4, %r9			# r9 = half in bytes (half*16)

	xorl	%r11d, %r11d		# s = 0
.Lblock_loop:
	cmpq	%rdi, %r11
	jae	.Lstage_next
	xorl	%r12d, %r12d		# k = 0
.Lk_loop:
	movq	%r9, %rax
	shrq	$4, %rax		# rax = half (complex)
	cmpq	%rax, %r12
	jae	.Lblock_next

	# rbx = byte offset of p = (s+k)*16
	movq	%r11, %rbx
	addq	%r12, %rbx
	shlq	$4, %rbx
	# rbp = byte offset of q = p + half*16
	leaq	(%rbx, %r9), %rbp

	# rax = byte offset of twiddle tw[k*stride]
	movq	%r12, %rax
	imulq	%r10, %rax
	shlq	$4, %rax

	movsd	(%rsi, %rax), %xmm0	# wr
	movsd	8(%rsi, %rax), %xmm1	# wi
	movsd	(%rcx, %rbp), %xmm2	# br
	movsd	8(%rcx, %rbp), %xmm3	# bi

	# tr = br*wr - bi*wi
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4		# br*wr
	movapd	%xmm3, %xmm5
	mulsd	%xmm1, %xmm5		# bi*wi
	subsd	%xmm5, %xmm4		# xmm4 = tr

	# ti = br*wi + bi*wr
	mulsd	%xmm1, %xmm2		# br*wi
	mulsd	%xmm0, %xmm3		# bi*wr
	addsd	%xmm2, %xmm3		# xmm3 = ti

	movsd	(%rcx, %rbx), %xmm0	# ar
	movsd	8(%rcx, %rbx), %xmm1	# ai

	# y[p] = a + t
	movapd	%xmm0, %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm5, (%rcx, %rbx)
	movapd	%xmm1, %xmm5
	addsd	%xmm3, %xmm5
	movsd	%xmm5, 8(%rcx, %rbx)

	# y[q] = a - t
	subsd	%xmm4, %xmm0
	subsd	%xmm3, %xmm1
	movsd	%xmm0, (%rcx, %rbp)
	movsd	%xmm1, 8(%rcx, %rbp)

	incq	%r12
	jmp	.Lk_loop

.Lblock_next:
	addq	%r8, %r11		# s += len
	jmp	.Lblock_loop

.Lstage_next:
	shlq	$1, %r8			# len *= 2
	shrq	$1, %r10		# stride /= 2
	jmp	.Lstage_loop

.Ldone:
	popq	%rbp
	popq	%rbx
	ret

	.size fft, .-fft

	.section .note.GNU-stack,"",@progbits
