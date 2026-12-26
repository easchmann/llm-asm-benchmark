```asm
	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function

# void jacobi1d(long tsteps /*rdi*/, long n /*rsi*/,
#               double *A /*rdx*/, double *B /*rcx*/)
#
# Register use (all caller-saved; no callee-saved regs are touched,
# no stack frame, no calls):
#   rdi  = tsteps (loop bound, unchanged)
#   rsi  = n (unchanged)
#   rdx  = A base pointer (unchanged)
#   rcx  = B base pointer (unchanged)
#   rax  = time counter t
#   r8   = element index i (addressing uses scale 8)
#   r9   = n - 5  (last valid 4-wide vector start index)
#   r10  = n - 2  (last interior index)
#   ymm4 = 3.0 in all four lanes (xmm4 low lane = scalar 3.0)
#   ymm0-ymm2 / xmm0 = loads and sums
#   ymm3 = vector result

# One stencil pass: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
# for i = 1 .. n-2, as a 4-wide AVX loop plus a scalar remainder.
# Expanded inline twice per time step; not a function call.
.macro JPASS src, dst
	movl	$1, %r8d		# i = 1
	cmpq	%r9, %r8		# need i <= n-5 for a full vector
	jg	.Lscalar\@
.Lvector\@:
	vmovupd	-8(%\src,%r8,8), %ymm0	# src[i-1 .. i+2]
	vmovupd	(%\src,%r8,8), %ymm1	# src[i   .. i+3]
	vmovupd	8(%\src,%r8,8), %ymm2	# src[i+1 .. i+4]
	vaddpd	%ymm1, %ymm0, %ymm3	# (src[i-1] + src[i])
	vaddpd	%ymm2, %ymm3, %ymm3	# + src[i+1]  (C association order)
	vdivpd	%ymm4, %ymm3, %ymm3	# / 3.0
	vmovupd	%ymm3, (%\dst,%r8,8)	# dst[i .. i+3]
	addq	$4, %r8
	cmpq	%r9, %r8
	jle	.Lvector\@
.Lscalar\@:
	cmpq	%r10, %r8		# 0..3 leftover elements, i <= n-2
	jg	.Lpassdone\@
.Lsloop\@:
	vmovsd	-8(%\src,%r8,8), %xmm0	# src[i-1]
	vaddsd	(%\src,%r8,8), %xmm0, %xmm0	# + src[i]
	vaddsd	8(%\src,%r8,8), %xmm0, %xmm0	# + src[i+1]
	vdivsd	%xmm4, %xmm0, %xmm0	# / 3.0
	vmovsd	%xmm0, (%\dst,%r8,8)	# dst[i]
	addq	$1, %r8
	cmpq	%r10, %r8
	jle	.Lsloop\@
.Lpassdone\@:
.endm

jacobi1d:
	testq	%rdi, %rdi		# tsteps <= 0: nothing to do
	jle	.Lexit
	leaq	-2(%rsi), %r10		# r10 = n - 2 (last interior index)
	leaq	-5(%rsi), %r9		# r9  = n - 5 (last vector start)
	testq	%r10, %r10		# n < 3: no interior elements
	jle	.Lexit
	vbroadcastsd .LC0(%rip), %ymm4	# 3.0 in all lanes
	xorl	%eax, %eax		# t = 0
.Ltsteps:
	JPASS	rdx, rcx		# B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0
	JPASS	rcx, rdx		# A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Ltsteps
.Lexit:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.align 8
.LC0:
	.double	3.0
