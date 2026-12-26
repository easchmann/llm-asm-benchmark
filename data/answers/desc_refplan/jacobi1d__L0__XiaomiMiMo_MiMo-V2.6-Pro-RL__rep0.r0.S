# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Half-step loop: each iteration reads through one pointer (src) and writes
# the interior of the other (dst), then the two pointers are swapped.  After
# 2*tsteps half-steps the pointers are back where they started.
#
# regs: rdi = remaining half-steps, rsi = n, rdx = src, rcx = dst,
#       rax = i, r8 = end of vector part, r9 = n-1 (exclusive end),
#       ymm2 = 3.0 in all four lanes.
# Only caller-saved registers are used; no stack frame.

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	leaq	-2(%rsi), %rax		# n - 2  (number of interior elements)
	andq	$-4, %rax		# floor((n-2)/4)*4
	leaq	1(%rax), %r8		# end (exclusive) of the vector part
	leaq	-1(%rsi), %r9		# n - 1 = end (exclusive) of the interior
	addq	%rdi, %rdi		# number of half-steps = 2 * tsteps
	jle	.Lret
	vbroadcastsd .Lthree(%rip), %ymm2	# 3.0 in all four lanes

.Lhalf:
	movl	$1, %eax		# i = 1

# vector part: i from 1 to r8 step 4; reads src[i-1..i+3], src[i..i+4],
# writes dst[i..i+3]; the highest element read is at most n-1.
.Lvec:
	cmpq	%r8, %rax
	jae	.Lscal
	vmovupd	-8(%rdx,%rax,8), %ymm0		# src[i-1 .. i+2]
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0	# + src[i .. i+3]
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm1	# + src[i+1 .. i+4]
	vdivpd	%ymm2, %ymm1, %ymm0		# / 3.0
	vmovupd	%ymm0, (%rcx,%rax,8)		# dst[i .. i+3]
	addq	$4, %rax
	jmp	.Lvec

# scalar tail: remaining interior elements, same arithmetic order.
.Lscal:
	cmpq	%r9, %rax
	jae	.Lnext
	vmovsd	-8(%rdx,%rax,8), %xmm0		# src[i-1]
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0	# + src[i]
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm1	# + src[i+1]
	vdivsd	%xmm2, %xmm1, %xmm0		# / 3.0
	vmovsd	%xmm0, (%rcx,%rax,8)		# dst[i]
	addq	$1, %rax
	jmp	.Lscal

.Lnext:
	xchgq	%rdx, %rcx			# swap source and destination
	decq	%rdi
	jne	.Lhalf

.Lret:
	vzeroupper
	ret

	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.p2align 3
.Lthree:
	.double	3.0
