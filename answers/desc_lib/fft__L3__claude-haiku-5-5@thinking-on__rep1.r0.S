	.text
	.globl	fft
	.type	fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
#
# Register use (after prologue):
#   r12 = n, r13 = tw, r14 = x, r15 = y
#   Bit-reversal phase: rbx = i, rbp = j, rax/rdx temporaries
#   Butterfly phase:    rbx = len, rbp = half, r8 = step (n/len),
#                       r10 = start, r11 = k, rdi = half*16,
#                       rax/rdx/rsi temporaries

fft:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# tw
	movq	%rdx, %r14		# x
	movq	%rcx, %r15		# y

	# ---- Bit-reversal copy: y[rev(i)] = x[i] ----
	xorl	%ebx, %ebx		# i = 0
	xorl	%ebp, %ebp		# j = 0 (bit-reversed counter)
.Lbr_loop:
	cmpq	%r12, %rbx
	jae	.Lbr_done
	movq	%rbx, %rax
	shlq	$4, %rax
	movupd	(%r14,%rax), %xmm0	# x[i]
	movq	%rbp, %rdx
	shlq	$4, %rdx
	movupd	%xmm0, (%r15,%rdx)	# y[j] = x[i]

	# advance j as bit-reversed increment
	movq	%r12, %rax
	shrq	$1, %rax		# m = n >> 1
.Lbr_m:
	testq	%rax, %rbp
	jz	.Lbr_m_done
	xorq	%rax, %rbp		# j ^= m
	shrq	$1, %rax		# m >>= 1
	jmp	.Lbr_m
.Lbr_m_done:
	orq	%rax, %rbp		# j |= m
	incq	%rbx
	jmp	.Lbr_loop
.Lbr_done:

	# ---- Butterfly stages (in place on y) ----
	movq	$2, %rbx		# len = 2
	movq	%r12, %r8
	shrq	$1, %r8			# step = n / 2

.Lstage:
	cmpq	%r12, %rbx
	ja	.Ldone			# while len <= n

	movq	%rbx, %rbp
	shrq	$1, %rbp		# half = len / 2
	movq	%rbp, %rdi
	shlq	$4, %rdi		# half * 16 (bytes)

	xorq	%r10, %r10		# start = 0
.Lstart:
	cmpq	%r12, %r10
	jae	.Lstage_next

	xorq	%r11, %r11		# k = 0
.Lk:
	cmpq	%rbp, %r11
	jae	.Lstart_next

	# w = tw[k*step]
	movq	%r11, %rax
	imulq	%r8, %rax
	shlq	$4, %rax
	movsd	(%r13,%rax), %xmm0	# wr
	movsd	8(%r13,%rax), %xmm1	# wi

	# rdx = byte offset of a = (start+k)*16
	leaq	(%r10,%r11), %rdx
	shlq	$4, %rdx
	# rsi = byte offset of b = a + half*16
	leaq	(%rdx,%rdi), %rsi

	movsd	(%r15,%rsi), %xmm2	# br
	movsd	8(%r15,%rsi), %xmm3	# bi

	# t = w * b
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4		# wr*br
	movapd	%xmm1, %xmm5
	mulsd	%xmm3, %xmm5		# wi*bi
	subsd	%xmm5, %xmm4		# tr = wr*br - wi*bi

	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6		# wr*bi
	movapd	%xmm1, %xmm7
	mulsd	%xmm2, %xmm7		# wi*br
	addsd	%xmm7, %xmm6		# ti = wr*bi + wi*br

	# load a
	movsd	(%r15,%rdx), %xmm8	# ar
	movsd	8(%r15,%rdx), %xmm9	# ai

	# y[a] = a + t ; y[b] = a - t
	movapd	%xmm8, %xmm10
	addsd	%xmm4, %xmm10
	movapd	%xmm9, %xmm11
	addsd	%xmm6, %xmm11
	subsd	%xmm4, %xmm8
	subsd	%xmm6, %xmm9

	movsd	%xmm10, (%r15,%rdx)
	movsd	%xmm11, 8(%r15,%rdx)
	movsd	%xmm8, (%r15,%rsi)
	movsd	%xmm9, 8(%r15,%rsi)

	incq	%r11
	jmp	.Lk

.Lstart_next:
	addq	%rbx, %r10		# start += len
	jmp	.Lstart

.Lstage_next:
	shlq	$1, %rbx		# len <<= 1
	shrq	$1, %r8			# step >>= 1
	jmp	.Lstage

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	fft, .-fft

	.section	.note.GNU-stack,"",@progbits
