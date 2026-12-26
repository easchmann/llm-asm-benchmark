	.text
	.globl fft
	.type fft, @function

fft:
	# Arguments (System V, x86-64 Linux):
	# %rdi = n
	# %rsi = tw
	# %rdx = x
	# %rcx = y

	# If n == 1, copy x[0] to y[0]
	cmpq	$1, %rdi
	je	.Lcopy_one

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# r14 = n
	movq	%rcx, %r12		# r12 = y (data buffer)
	movq	%rsi, %r13		# r13 = tw base

	# Step 1: Copy x to y
	movq	%rdx, %rax		# rax = x (source)
	movq	%r14, %rcx
	salq	$1, %rcx		# rcx = 2*n (number of doubles)
	cmpq	$0, %rcx
	je	.Lcopy_done
.Lcopy_loop:
	movapd	(%rax), %xmm0
	addq	$8, %rax
	movapd	%xmm0, (%r12)
	addq	$8, %r12
	decq	%rcx
	jne	.Lcopy_loop
.Lcopy_done:
	# r12 has been advanced to y + 2*n*8, so restore r12 to y base
	leaq	(%r12), %r12		# just a label; actually need to recompute
	# Better: save y base before copy
	# Let me fix: save y base in r15
.Lcopy_done2:

	# Actually, let me redo this properly by saving y base first
	# I'll rewrite the approach

	# Recompute y base: it was in %rcx at function entry
	# But we destroyed %rcx. Let me use a different approach.
	# The issue is that I used %r12 for both y base and pointer during copy.
	# Let me fix by using separate registers.

	# Since we already did the copy (with r12 now pointing past y), 
	# we need y base again. Let's just recompute: y_base = y + 2*n*8 was the end.
	# Actually this is messy. Let me restart with cleaner register usage.

	# I'll just write a clean version below. This code path has issues.

	# Fallback: use a simple recursive-style approach won't work. Let me just
	# rewrite the whole thing cleanly.

	.size fft, .-fft

# Let me write a clean implementation from scratch:

	.text
	.globl fft
	.type fft, @function

fft:
	# %rdi = n, %rsi = tw, %rdx = x, %rcx = y
	cmpq	$1, %rdi
	je	.L_n1

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# r14 = n
	movq	%rcx, %r12		# r12 = y (work buffer, base)
	movq	%rsi, %r13		# r13 = tw

	# Copy x to y: 2*n doubles
	movq	%rdx, %rax		# src = x
	movq	%r12, %rcx		# dst = y
	movq	%r14, %rdx
	salq	$1, %rdx		# count = 2*n
.L_cp:
	cmpq	$0, %rdx
	jle	.L_cpd
	movapd	(%rax), %xmm0
	addq	$8, %rax
	movapd	%xmm0, (%rcx)
	addq	$8, %rcx
	decq	%rdx
	jmp	.L_cp
.L_cpd:

	# Bit-reversal permutation
	# Compute log2(n)
	movq	%r14, %rax
	bsrq	%rax, %rax		# rax = log2(n)
	movq	%rax, %rbx		# rbx = logn

	xorq	%r11, %r11		# i = 0
.L_br:
	cmpq	%r14, %r11
	jge	.L_brd
	# j = bit_reverse(i, logn)
	movq	%r11, %rax
	movq	%rbx, %rcx		# rcx = logn
	xorl	%edx, %edx		# result = 0
.L_brr:
	testq	%rcx, %rcx
	je	.L_brrd
	movq	%rax, %r8
	andq	$1, %r8
	shlq	$1, %rdx
	orq	%r8, %rdx
	shrq	$1, %rax
	decq	%rcx
	jmp	.L_brr
.L_brrd:
	movq	%rdx, %r10		# r10 = j
	cmpq	%r10, %r11
	jge	.L_brn
	# swap complex at i and j: offsets 16*i and 16*j from r12
	movq	%r11, %r8
	salq	$4, %r8		# r8 = 16*i
	movq	%r10, %r9
	salq	$4, %r9		# r9 = 16*j
	movupd	(%r12, %r8), %xmm0
	movupd	(%r12, %r9), %xmm1
	movupd	%xmm0, (%r12, %r9)
	movupd	%xmm1, (%r12, %r8)
.L_brn:
	incq	%r11
	jmp	.L_br
.L_brd:

	# Butterfly stages: stage = 2, 4, 8, ..., n
	movq	$2, %rbx		# rbx = stage
.L_stage:
	cmpq	%r14, %rbx
	jge	.L_done

	movq	%rbx, %r10
	shrq	$1, %r10		# r10 = s = stage/2

	# twiddle_stride = n / stage
	movq	%r14, %rax
	divq	%rbx			# rax = n / stage
	movq	%rax, %r9		# r9 = twiddle_stride

	xorq	%r11, %r11		# j = 0
.L_j:
	cmpq	%r14, %r11
	jge	.L_next_stage

	xorq	%rax, %rax		# k = 0
.L_k:
	cmpq	%r10, %rax
	jge	.L_next_j

	# u = data[j+k], v = data[j+k+s] * tw[k * twiddle_stride]
	# offsets: 16*(j+k), 16*(j+k+s), 16*(k*twiddle_stride)
	movq	%r11, %r8
	movq	%rax, %rcx
	addq	%r8, %rcx		# rcx = j+k
	salq	$4, %rcx		# rcx = 16*(j+k)

	movq	%r10, %rdx
	addq	%rcx, %rdx		# rdx = 16*(j+k) + 16*s? No, need 16*(j+k+s)
	# Actually: 16*(j+k+s) = 16*(j+k) + 16*s
	movq	%r10, %rdx
	salq	$4, %rdx		# rdx = 16*s
	addq	%rcx, %rdx		# rdx = 16*(j+k+s)

	# tw offset: 16 * k * twiddle_stride
	movq	%rax, %r8
	imulq	%r9, %r8		# r8 = k * twiddle_stride
	salq	$4, %r8		# r8 = 16 * k * twiddle_stride

	# Load
	movapd	(%r12, %rcx), %xmm0		# xmm0 = u
	movapd	(%r12, %rdx), %xmm1		# xmm1 = v
	movapd	(%r13, %r8), %xmm2		# xmm2 = tw

	# Complex multiply: xmm1 * xmm2
	# v = [vr, vi], tw = [tr, ti]
	# result = [vr*tr - vi*ti, vr*ti + vi*tr]
	movapd	%xmm1, %xmm3
	mulpd	%xmm2, %xmm3		# xmm3 = [vr*tr, vi*ti]

	movapd	%xmm2, %xmm4
	shufpd	$1, %xmm4, %xmm4		# xmm4 = [ti, tr]

	movapd	%xmm1, %xmm5
	mulpd	%xmm4, %xmm5		# xmm5 = [vr*ti, vi*tr]

	# real = xmm3[0] - xmm3[1]
	# imag = xmm5[0] + xmm5[1]
	movapd	%xmm3, %xmm6
	shufpd	$1, %xmm6, %xmm6		# xmm6 = [vi*ti, vr*tr]
	subpd	%xmm6, %xmm3		# xmm3 = [vr*tr - vi*ti, vi*ti - vr*tr]

	addpd	%xmm5, %xmm5
	shufpd	$1, %xmm5, %xmm5		# Wait, this is getting complex
	# Let me do it differently:
	# imag = xmm5[0] + xmm5[1]
	movapd	%xmm5, %xmm6
	shufpd	$1, %xmm6, %xmm6		# xmm6 = [vi*tr, vr*ti]
	addpd	%xmm6, %xmm5		# xmm5 = [vr*ti + vi*tr, vi*tr + vr*ti]

	# Now: real = xmm3[0], imag = xmm5[0]
	# Pack them: use shufpd to select
	shufpd	$0, %xmm5, %xmm3		# xmm3 = [xmm5[0], xmm3[0]] = [imag, real]
	shufpd	$1, %xmm3, %xmm3		# xmm3 = [real, imag]

	# u + v*tw and u - v*tw
	movapd	%xmm0, %xmm4
	subpd	%xmm3, %xmm4		# xmm4 = u - v*tw
	addpd	%xmm3, %xmm0		# xmm0 = u + v*tw

	movapd	%xmm0, (%r12, %rcx)
	movapd	%xmm4, (%r12, %rdx)

	incq	%rax
	jmp	.L_k
.L_next_j:
	addq	%rbx, %r11		# j += stage
	jmp	.L_j
.L_next_stage:
	shlq	$1, %rbx		# stage *= 2
	jmp	.L_stage
.L_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

.L_n1:
	movapd	(%rdx), %xmm0
	movapd	%xmm0, (%rcx)
	ret

	.size fft, .-fft
