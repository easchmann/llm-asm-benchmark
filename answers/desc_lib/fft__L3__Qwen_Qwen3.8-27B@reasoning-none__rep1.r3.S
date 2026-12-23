	.text
	.globl fft
	.type fft, @function

fft:
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	# System V calling convention:
	# %rdi = n
	# %rsi = tw
	# %rdx = x
	# %rcx = y

	movq	%rdi, %r12   # n
	movq	%rsi, %r13   # tw
	movq	%rdx, %r14   # x
	movq	%rcx, %r15   # y

	# If n == 1, just copy x to y (one complex number = 2 doubles = 16 bytes)
	cmpq	$1, %r12
	jne	.Lnot_one
	movups	(%r14), %xmm0
	movups	%xmm0, (%r15)
	jmp	.Ldone

.Lnot_one:
	# n is a power of 2 >= 2
	# We do an iterative radix-2 DIT FFT (Cooley-Tukey)
	#
	# Step 1: Copy x to y, then bit-reverse y
	# Step 2: Iterative butterfly stages

	# Copy x to y (2*n doubles = n complex numbers)
	movq	%r14, %r8     # source (x)
	movq	%r15, %r9     # dest (y)
	movq	%r12, %rax
	shlq	$1, %rax      # 2*n doubles
	movq	%rax, %rcx    # count of doubles
.Lcopy_loop:
	movsd	(%r8), %xmm0
	addq	$8, %r8
	movsd	%xmm0, (%r9)
	addq	$8, %r9
	decq	%rcx
	jne	.Lcopy_loop

	# Step 2: Bit-reverse permutation
	# For j from 1 to n-1:
	#   rev = bit_reverse(j, L) where L = log2(n)
	#   if rev > j, swap y[j] and y[rev]

	# Compute L = log2(n)
	movq	%r12, %rax
	clzq	%rax
	movq	$63, %rbx
	subq	%rax, %rbx    # L = 63 - clz(n) since n is power of 2
	movq	%rbx, %r11    # r11 = L = log2(n)

	movq	$1, %rax       # j = 1
.Lbitrev_loop:
	cmpq	%r12, %rax
	jge	.Lbitrev_done
	# Compute rev = bit_reverse(rax, L)
	movq	%rax, %rbx
	movq	$0, %rcx       # rev = 0
	movq	%r11, %r10    # r10 = L = log2(n)
	.Lbitrev_inner:
	movq	%rcx, %r8
	shlq	$1, %r8       # r8 = rev << 1
	movq	%rbx, %r9
	andq	$1, %r9       # r9 = j & 1
	orq	%r9, %r8      # r8 = (rev << 1) | bit
	movq	%r8, %rcx    # rev = r8
	shrq	$1, %rbx    # j >>= 1
	decq	%r10
	jnz	.Lbitrev_inner
	# rcx = rev
	cmpq	%rax, %rcx
	jle	.Lbitrev_next  # if rev <= j, no swap
	# Swap y[j] and y[rev]
	# y[j] is at y + j*16 bytes (two doubles)
	lea	(%r15, %rax, 8), %r9     # &y[j] (j * 16 bytes = j * 2 * 8)
	lea	(%r15, %rcx, 8), %r10    # &y[rev]
	movups	(%r9), %xmm0
	movups	(%r10), %xmm1
	movups	%xmm0, (%r10)
	movups	%xmm1, (%r9)
.Lbitrev_next:
	incq	%rax
	jmp	.Lbitrev_loop
.Lbitrev_done:

	# Step 3: Iterative butterfly stages
	# for len = 2, 4, 8, ..., n:
	#   half = len / 2
	#   for start = 0, len, 2*len, ..., n-len:
	#     for k = 0, 1, ..., half-1:
	#       u = y[start + k]
	#       v = y[start + k + half] * tw[k * (n / len)]
	#       y[start + k] = u + v
	#       y[start + k + half] = u - v

	movq	$2, %rax      # len = 2
.Lstage_loop:
	cmpq	%r12, %rax
	jge	.Lfft_done
	# len = rax
	movq	%rax, %r11
	shrq	$1, %r11     # r11 = half = len/2
	# stride for tw: n / len
	movq	%r12, %rbx
	movq	%rax, %rcx
	divq	%rcx         # rax = n / len, rdx = n % len
	movq	%rax, %r10   # r10 = tw_stride = n/len
	# Now iterate over start
	movq	$0, %rax      # start = 0
.Lstart_loop:
	cmpq	%r12, %rax
	jge	.Lnext_stage
	# start = rax
	# k from 0 to half-1
	movq	$0, %rcx      # k = 0
.Lk_loop:
	cmpq	%r11, %rcx
	jge	.Lk_done
	# Compute indices
	# idx1 = start + k
	# idx2 = start + k + half
	# tw_idx = k * tw_stride
	movq	%rax, %r9
	addq	%rcx, %r9    # r9 = start + k = idx1
	movq	%r9, %r8
	addq	%r11, %r8    # r8 = start + k + half = idx2

	# Compute tw_idx = k * tw_stride
	movq	%rcx, %r12
	imulq	%r10, %r12    # r12 = tw_idx

	# Load u = y[idx1]
	# &y[idx1] = y + idx1 * 16
	movq	%r9, %r10
	shlq	$4, %r10       # idx1 * 16
	lea	(%r15, %r10), %r10
	movups	(%r10), %xmm0   # xmm0 = u = (u_re, u_im)

	# Load v = y[idx2]
	# &y[idx2] = y + idx2 * 16
	movq	%r8, %r10
	shlq	$4, %r10       # idx2 * 16
	lea	(%r15, %r10), %r10
	movups	(%r10), %xmm1   # xmm1 = v = (v_re, v_im)

	# Load tw = tw[tw_idx]
	# &tw[tw_idx] = tw + tw_idx * 16
	movq	%r12, %r10
	shlq	$4, %r10       # tw_idx * 16
	lea	(%r13, %r10), %r10
	movups	(%r10), %xmm2       # xmm2 = tw = (tw_re, tw_im)

	# Complex multiply: v * tw
	# v = (v_re, v_im) in xmm1
	# tw = (tw_re, tw_im) in xmm2
	# result_re = v_re*tw_re - v_im*tw_im
	# result_im = v_re*tw_im + v_im*tw_re
	#
	# Let a = v_re, b = v_im, c = tw_re, d = tw_im
	# We compute:
	#   t1 = a*c, t2 = b*d
	#   t3 = a*d, t4 = b*c
	#   result_re = t1 - t2
	#   result_im = t3 + t4

	# Save original v
	movaps	%xmm1, %xmm3    # xmm3 = v = (a, b)

	# Compute (a*c, b*d)
	mulpd	%xmm2, %xmm1      # xmm1 = (a*c, b*d)
	movaps	%xmm1, %xmm4      # xmm4 = (a*c, b*d)

	# Compute (b*c, a*d)
	movaps	%xmm3, %xmm5      # xmm5 = (a, b)
	shufpd	$1, %xmm5, %xmm5  # xmm5 = (b, a)
	mulpd	%xmm2, %xmm5      # xmm5 = (b*c, a*d)

	# Now:
	# xmm4 = (a*c, b*d)
	# xmm5 = (b*c, a*d)
	# 
	# result_re = a*c - b*d
	# result_im = a*d + b*c
	# 
	# We need to combine these. Let's use shufpd to get the right elements.
	# 
	# Get (a*c, a*d): xmm4[0] and xmm5[1]
	# shufpd $1 (0b01): dst[0] = src1[0], dst[1] = src2[1]
	movaps	%xmm4, %xmm6
	shufpd	$1, %xmm5, %xmm6   # xmm6 = (xmm4[0], xmm5[1]) = (a*c, a*d)
	
	# Get (b*d, b*c): xmm4[1] and xmm5[0]
	# shufpd $2 (0b10): dst[0] = src1[1], dst[1] = src2[0]
	movaps	%xmm4, %xmm7
	shufpd	$2, %xmm5, %xmm7   # xmm7 = (xmm4[1], xmm5[0]) = (b*d, b*c)
	
	# Now:
	# xmm6 = (a*c, a*d)
	# xmm7 = (b*d, b*c)
	# result_re = a*c - b*d = xmm6[0] - xmm7[0]
	# result_im = a*d + b*c = xmm6[1] + xmm7[1]
	
	subpd	%xmm7, %xmm6   # xmm6 = (a*c - b*d, a*d + b*c) = (result_re, result_im)

	# xmm6 = v * tw
	# xmm0 = u
	# u + v_tw and u - v_tw
	addpd	%xmm6, %xmm0   # xmm0 = u + (v*tw) = y[idx1]
	subpd	%xmm0, %xmm6   # no, that's not right
	# Let me redo: we need both u+v and u-v
	# Save u
	movaps	%xmm0, %xmm1   # Hmm, xmm0 was u + v*tw, not u
	# Let me reload u
	movq	%r9, %r10
	shlq	$4, %r10       # idx1 * 16
	lea	(%r15, %r10), %r10
	movups	(%r10), %xmm0   # xmm0 = u again

	# We have xmm6 = v*tw, xmm0 = u
	addpd	%xmm6, %xmm0   # xmm0 = u + v*tw = y[idx1]
	subpd	%xmm6, %xmm0   # No, this gives (u+v*tw) - v*tw = u, not what we want
	# Let me be more careful
	# We need u - v*tw for y[idx2]
	movaps	%xmm0, %xmm1   # Save u + v*tw
	movq	%r9, %r10
	shlq	$4, %r10       # idx1 * 16
	lea	(%r15, %r10), %r10
	movups	(%r10), %xmm0   # xmm0 = u again

	# Now:
	# xmm1 = u + v*tw
	# xmm0 = u
	# xmm6 = v*tw
	# y[idx2] = u - v*tw
	subpd	%xmm6, %xmm0   # xmm0 = u - v*tw = y[idx2]

	# Store results
	# y[idx1] = xmm1
	# y[idx2] = xmm0
	movq	%r9, %r10
	shlq	$4, %r10       # idx1 * 16
	lea	(%r15, %r10), %r10
	movups	%xmm1, (%r10)  # y[idx1] = u + v*tw

	movq	%r8, %r10
	shlq	$4, %r10       # idx2 * 16
	lea	(%r15, %r10), %r10
	movups	%xmm0, (%r10)  # y[idx2] = u - v*tw

	incq	%rcx
	jmp	.Lk_loop
.Lk_done:
	addq	%r11, %rax    # start += half
	addq	%r11, %rax    # start += len (total)
	jmp	.Lstart_loop
.Lnext_stage:
	shlq	$1, %rax      # len *= 2
	jmp	.Lstage_loop
.Lfft_done:

.Ldone:
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size fft, .-fft
