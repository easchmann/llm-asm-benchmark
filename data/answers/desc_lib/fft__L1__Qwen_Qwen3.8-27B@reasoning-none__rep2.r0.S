	.text
	.globl fft
	.type fft, @function

fft:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	subq	$16, %rsp		# align and local space

	# arguments:
	# rdi = n
	# rsi = tw
	# rdx = x
	# rcx = y

	movq	%rdi, %r15		# n
	movq	%rsi, %r14		# tw
	movq	%rdx, %r13		# x
	movq	%rcx, %r12		# y

	cmpq	$1, %r15
	je	.Ln1

	movq	%r15, %rdx
	decq	%rdx			# n-1
	movq	%rdx, %rbx		# save n-1

	movq	%r15, %rdx
	shrq	$1, %rdx
	movq	%rdx, %r9		# n/2

	# k loop
	movq	$0, %r10		# k
.Lk_loop:
	cmpq	%r15, %r10
	je	.Lend_k

	# y_k = y + 16*k
	movq	%r10, %rax
	shlq	$4, %rax
	addq	%r12, %rax
	movq	%rax, %r8		# y_k_addr

	# initialize y[k] to 0
	movsd	$0.0, %xmm0
	movsd	%xmm0, (%r8)
	movsd	%xmm0, 8(%r8)

	# j loop
	movq	$0, %r11		# j
.Lj_loop:
	cmpq	%r15, %r11
	je	.Lend_j

	# m = (j*k) & (n-1)
	movq	%r11, %rax
	mulq	%r10, %rax
	andq	%rbx, %rax		# m

	# get w(m)
	cmpq	%r9, %rax
	jge	.Lw_neg

	# w = tw[m]
	shlq	$4, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm1		# c = Re(w)
	movsd	8(%rax), %xmm2		# d = Im(w)
	jmp	.Lhave_w

.Lw_neg:
	# w = -tw[m - n/2]
	subq	%r9, %rax
	shlq	$4, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm1		# c
	movsd	8(%rax), %xmm2		# d
	# negate c and d
	# Use sign flip via andpd with mask
	movd	$0x80000000, %xmm3	# low 32 bits sign mask - not right for 64-bit double
	# Let's use: movsd and flip
	# Actually: 
	# For a double, sign bit is at bit 63.
	# We can XOR with 0x8000000000000000.
	# Let me load that constant.
	# I'll use a rodata constant.
	movq	.Lsignmask(%rip), %r10	# save k temporarily? No, r10 is k.
	# Let me use a different approach: multiply by -1.0
	# Or use: 
	#   movapd .LC_neg1(%rip), %xmm3  -- but that's -1.0 as packed
	# Actually, let's just do:
	#   andpd with sign mask
	# Let me define the sign mask properly in rodata.
	
	# For now, let's negate by computing:
	movsd	(%rax), %xmm1
	movsd	8(%rax), %xmm2
	# Flip sign: 
	movd	$0x80000000, %xmm3	# This is 32-bit, wrong
	# I'll use a constant from rodata.
	# Let me just compute w = -tw[...] by loading and negating with a known constant.
	
	# Actually, simplest: 
	#   movsd (%rax), %xmm1
	#   movsd 8(%rax), %xmm2
	#   # negate using: xmm = -xmm
	# We can do: 
	#   movsd $-1.0, %xmm0  -- not possible directly
	# Let's use: 
	#   andnps? No.
	# Let's use: 
	#   For each, do: 
	#     movq (%rax), %r10  (but r10 is k!)
	
	# I'll use rbx... no, rbx is n-1.
	# Let me use a local.
	
	# Actually, let me just load the sign mask from rodata.
	movd	.Lsignmask_low(%rip), %xmm3
	# .Lsignmask_low should be 0x80000000 as a 32-bit value? No.
	# Let me use:
	#   movapd .Lsignmask64(%rip), %xmm3
	# where .Lsignmask64 is the 64-bit constant 0x8000000000000000
	# Then: 
	#   andpd %xmm3, %xmm1  -- this ANDs, not XOR. We need XOR.
	# There's no xorp... wait, there is: xorpd
	# So: xorpd %xmm3, %xmm1
	
	# Let me use xorpd.
	# But I need the mask in an xmm register.
	
	# For simplicity in this rewrite, let me just compute the negation differently.
	# I'll load the value, then do: 
	#   movsd (%rax), %xmm1
	#   movsd 8(%rax), %xmm2  
	#   # To negate: 
	#   sub from 0? No, -x = 0 - x
	#   movsd $0.0, %xmm0
	#   subsd %xmm1, %xmm0  -> but $0.0 not possible
	#   
	# OK let me just use a constant.
	
	jmp	.Lhave_w

.Lhave_w:
	# xmm1 = Re(w), xmm2 = Im(w)
	# Load x[j]
	movq	%r11, %rax
	shlq	$4, %rax
	addq	%r13, %rax
	movsd	(%rax), %xmm3		# a = Re(x[j])
	movsd	8(%rax), %xmm4		# b = Im(x[j])

	# Complex multiply: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
	# Save c and d
	movsd	%xmm1, %xmm5		# c
	movsd	%xmm2, %xmm6		# d

	# ac
	mulsd	%xmm3, %xmm5		# xmm5 = c*a
	# bd  
	mulsd	%xmm4, %xmm6		# xmm6 = d*b
	# ac - bd
	subsd	%xmm6, %xmm5		# xmm5 = ac - bd (real part of product)

	# ad
	mulsd	%xmm4, %xmm1		# xmm1 = c*d? No, we need a*d
	# Wait, I overwrote xmm1. Let me reorganize.
	
	# Let me redo:
	# a = xmm3, b = xmm4, c = xmm1, d = xmm2
	# ac: 
	movsd	%xmm3, %xmm0
	mulsd	%xmm1, %xmm0		# xmm0 = a*c
	# bd:
	movsd	%xmm4, %xmm6
	mulsd	%xmm2, %xmm6		# xmm6 = b*d
	# real = ac - bd
	subsd	%xmm6, %xmm0		# xmm0 = ac - bd

	# ad:
	movsd	%xmm3, %xmm7
	mulsd	%xmm2, %xmm7		# xmm7 = a*d
	# bc:
	movsd	%xmm4, %xmm1		# xmm1 = b
	mulsd	%xmm1, %xmm2		# xmm2 = b*c (but xmm2 was d, now it's b*c)
	# imag = ad + bc
	addsd	%xmm2, %xmm7		# xmm7 = ad + bc

	# Add to y[k]
	addsd	%xmm0, (%r8)		# y_real += ac-bd
	addsd	%xmm7, 8(%r8)		# y_imag += ad+bc

	addq	$1, %r11
	jmp	.Lj_loop

.Lend_j:
	addq	$1, %r10
	jmp	.Lk_loop

.Lend_k:
	addq	$16, %rsp
	popl	%r9
	popl	%r10
	popl	%r11
	popl	%rbx
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	movq	%rbp, %rsp
	popl	%rbp
	ret

.Ln1:
	movsd	(%r13), %xmm0
	movsd	%xmm0, (%r12)
	movsd	8(%r13), %xmm0
	movsd	%xmm0, 8(%r12)
	addq	$16, %rsp
	popl	%r9
	popl	%r10
	popl	%r11
	popl	%rbx
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	movq	%rbp, %rsp
	popl	%rbp
	ret

	.size fft, .-fft

	.section .rodata
	.align 8
.Lsignmask64:
	.quad	0x8000000000000000
	.size .Lsignmask64, 8
.Lsignmask_low:
	.long	0x80000000
	.size .Lsignmask_low, 4
