	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function

# void jacobi1d(long tsteps /*rdi*/, long n /*rsi*/,
#               double *A /*rdx*/, double *B /*rcx*/)
#
# Register use (all caller-saved; no callee-saved registers are touched,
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
# for i = 1 .. n-2, as a 4-wide AVX loop plus a scalar remainder loop.
# Expanded inline twice per time step; it is not a function call.
.macro JPASS src, dst
	movl	$1, %r8d
	cmpq	%r9, %r8
	jg	.Lscalar\@
.Lvector\@:
	vmovupd	-8(%\src,%r8,8), %ymm0
	vmovupd	(%\src,%r8,8), %ymm1
	vmovupd	8(%\src,%r8,8), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vdivpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%\dst,%r8,8)
	addq	$4, %r8
	cmpq	%r9, %r8
	jle	.Lvector\@
.Lscalar\@:
	cmpq	%r10, %r8
	jg	.Lpassdone\@
.Lsloop\@:
	vmovsd	-8(%\src,%r8,8), %xmm0
	vaddsd	(%\src,%r8,8), %xmm0, %xmm0
	vaddsd	8(%\src,%r8,8), %xmm0, %xmm0
	vdivsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%\dst,%r8,8)
	addq	$1, %r8
	cmpq	%r10, %r8
	jle	.Lsloop\@
.Lpassdone\@:
.endm

jacobi1d:
	testq	%rdi, %rdi
	jle	.Lexit
	leaq	-2(%rsi), %r10
	leaq	-5(%rsi), %r9
	testq	%r10, %r10
	jle	.Lexit
	vbroadcastsd .LC0(%rip), %ymm4
	xorl	%eax, %eax
.Ltsteps:
	JPASS	rdx, rcx
	JPASS	rcx, rdx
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
