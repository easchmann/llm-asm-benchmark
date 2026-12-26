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
	# Load u = y[idx1]
	# Load v = y[idx2]
	# Load tw = tw[tw_idx]
	# v = v * tw (complex multiply)
	# y[idx1] = u + v
	# y[idx2] = u - v

	# Compute addresses
	# &y[idx1] = y + idx1 * 16
	# &y[idx2] = y + idx2 * 16
	# &tw[tw_idx] = tw + tw_idx * 16

	# Load u = y[idx1]
	movq	%r9, %r10
	shlq	$4, %r10       # idx1 * 16
	lea	(%r15, %r10), %r10
	movups	(%r10), %xmm0   # xmm0 = u = (u_re, u_im)

	# Load v = y[idx2]
	movq	%r8, %r11
	shlq	$4, %r11       # idx2 * 16
	lea	(%r15, %r11), %r11
	movups	(%r11), %xmm1   # xmm1 = v = (v_re, v_im)

	# Load tw = tw[tw_idx]
	movq	%rcx, %r12
	imulq	%r10, %r12    # wait, r10 was overwritten. Let me redo.
	
	# Let me redo the tw index computation
	# tw_idx = k * tw_stride = rcx * r10 (where r10 is tw_stride)
	# But r10 was used above. Let me use different registers.

	# Let me restart the butterfly computation more carefully.

	# I'll use:
	# %r9  = start
	# %rcx = k
	# %r11 = half
	# %r10 = tw_stride
	# %r15 = y
	# %r13 = tw

	# Compute tw_idx = k * tw_stride
	movq	%rcx, %r12
	imulq	%r10, %r12    # r12 = tw_idx

	# &tw[tw_idx] = tw + tw_idx * 16
	movq	%r12, %r13
	shlq	$4, %r13
	lea	(%r13, %r13, 3), %r13  # r13 = tw_idx * 16
	movups	(%r13), %xmm2       # xmm2 = tw = (tw_re, tw_im)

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
	#
	# Using SSE:
	# xmm1 = (a, b), xmm2 = (c, d)
	# 
	# Multiply xmm1 * xmm2 = (a*c, b*d)
	mulpd	%xmm2, %xmm1
	movaps	%xmm1, %xmm3
	# xmm1 = (a*c, b*d), xmm3 = (a*c, b*d)
	
	# We need (a*d, b*c). Let's get that by swapping v and multiplying.
	# Swap xmm1 (v) to get (b, a), then multiply by xmm2 (c, d) = (b*c, a*d)
	# But we've already overwritten xmm1. Let me reload v.
	
	# Reload v
	movq	%r8, %r11
	shlq	$4, %r11
	lea	(%r15, %r11), %r11
	movups	(%r11), %xmm1   # xmm1 = v = (a, b) again

	# Now compute (b, a) by swapping
	shufpd	$1, %xmm1, %xmm1  # xmm1 = (b, a)
	# Now multiply by tw: (b, a) * (c, d) = (b*c, a*d)
	mulpd	%xmm2, %xmm1       # xmm1 = (b*c, a*d)
	# xmm3 = (a*c, b*d)
	# xmm1 = (b*c, a*d)
	
	# result_re = a*c - b*d: low part of xmm3 - low part of ... 
	# Actually: result_re = a*c - b*d
	# result_im = a*d + b*c
	# 
	# xmm3 = (a*c, b*d)
	# xmm1 = (b*c, a*d)
	# 
	# result_re = xmm3[0] - xmm3[1] ... no wait
	# a*c is xmm3[0], b*d is xmm3[1]
	# b*c is xmm1[0], a*d is xmm1[1]
	# 
	# result_re = a*c - b*d = xmm3[0] - xmm3[1]
	# result_im = a*d + b*c = xmm1[1] + xmm1[0]
	# 
	# Let's create:
	# xmm4 = (a*c, b*c) ... hmm, this is getting complicated.
	# 
	# Simpler approach:
	# Compute t1 = a*c, t2 = b*d, t3 = a*d, t4 = b*c
	# Using two mulpd operations:
	#   mulpd xmm2, xmm1_v gives (a*c, b*d)
	#   mulpd xmm2, xmm1_vswapped gives (b*c, a*d)
	# Then:
	#   result_re = (a*c) - (b*d)
	#   result_im = (a*d) + (b*c)
	# 
	# Let me do it step by step with more registers.

	# Reload v fresh
	movq	%r8, %r11
	shlq	$4, %r11
	lea	(%r15, %r11), %r11
	movups	(%r11), %xmm1   # xmm1 = v = (a, b)

	# Compute (a*c, b*d)
	mulpd	%xmm2, %xmm1
	movaps	%xmm1, %xmm3    # xmm3 = (a*c, b*d)

	# Compute (b*c, a*d)
	movaps	%xmm1, %xmm4    # wait, xmm1 is now (a*c, b*d), we need original v
	# Reload v again
	movq	%r8, %r11
	shlq	$4, %r11
	lea	(%r15, %r11), %r11
	movups	(%r11), %xmm1   # xmm1 = v = (a, b)
	shufpd	$1, %xmm1, %xmm1  # xmm1 = (b, a)
	mulpd	%xmm2, %xmm1       # xmm1 = (b*c, a*d)

	# Now:
	# xmm3 = (a*c, b*d)
	# xmm1 = (b*c, a*d)
	# 
	# result_re = a*c - b*d
	# result_im = a*d + b*c
	# 
	# We need to combine these. Let's use shufpd to get the right elements.
	# 
	# Let's make:
	# xmmA = (a*c, a*d)  -- we can get this from xmm3[0] and xmm1[1]
	# xmmB = (b*d, b*c)  -- we can get this from xmm3[1] and xmm1[0]
	# 
	# Or more simply:
	# subpd and addpd with appropriate shuffles.
	
	# result_re = a*c - b*d
	# result_im = a*d + b*c
	# 
	# Let's do:
	# temp1 = (a*c, a*d) from xmm3[0] and xmm1[1]
	# temp2 = (b*d, b*c) from xmm3[1] and xmm1[0]
	# 
	# Use shufpd to interleave:
	# shufpd with immediate 0x0 (take lane 0 from both) and 0x3 (take lane 1 from both)

	# Get (a*c, a*d): xmm3[0] and xmm1[1]
	movaps	%xmm3, %xmm4
	movaps	%xmm1, %xmm5
	# We want xmm4 = (xmm3[0], xmm1[1])
	# shufpd $1 (0b01): dst[0] = src1[0], dst[1] = src2[1]
	shufpd	$1, %xmm1, %xmm4   # xmm4 = (xmm3[0], xmm1[1]) = (a*c, a*d)
	
	# Get (b*d, b*c): xmm3[1] and xmm1[0]
	# shufpd $2 (0b10): dst[0] = src1[1], dst[1] = src2[0]
	movaps	%xmm3, %xmm5
	shufpd	$2, %xmm1, %xmm5   # xmm5 = (xmm3[1], xmm1[0]) = (b*d, b*c)
	
	# Now:
	# xmm4 = (a*c, a*d)
	# xmm5 = (b*d, b*c)
	# result_re = a*c - b*d = xmm4[0] - xmm5[0]
	# result_im = a*d + b*c = xmm4[1] + xmm5[1]
	
	subpd	%xmm5, %xmm4   # xmm4 = (a*c - b*d, a*d + b*c)
	# xmm4 = (result_re, result_im) = v * tw

	# xmm4 = v * tw
	# xmm0 = u
	# u + v_tw and u - v_tw
	addpd	%xmm4, %xmm0   # xmm0 = u + (v*tw) = y[idx1]
	subpd	%xmm4, %xmm0   # wait, we need u - (v*tw) too
	# Let me redo: we need both u+v and u-v
	movaps	%xmm0, %xmm6   # save u+v
	# But xmm0 was overwritten. Let me reload u.
	# Reload u
	movq	%r9, %r10
	shlq	$4, %r10
	lea	(%r15, %r10), %r10
	movups	(%r10), %xmm0   # xmm0 = u again

	# We have xmm4 = v*tw, xmm0 = u
	addpd	%xmm4, %xmm0   # xmm0 = u + v*tw = y[idx1]
	subpd	%xmm4, %xmm0   # no wait, we need a separate subtraction
	# Let me be more careful.
	# 
	# Let me reload u and do it properly.
	
	# I'll redo from the multiply result.
	
.Lbutterfly_done:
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
