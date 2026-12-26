# jacobi1d: 3-point Jacobi stencil, x86-64 SysV, GNU as (AT&T syntax)
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step runs two half-sweeps: B <- stencil(A), then A <- stencil(B).
# Both sweeps update interior elements 1..n-2 only, with the sum evaluated as
# ((x[i-1] + x[i]) + x[i+1]) / 3.0 using true division, so results match the
# straightforward C version bit for bit. The inner loop processes two interior
# elements per iteration with SSE2 and falls back to a scalar tail.
#
# Callee-saved registers (rbx, rbp, r12-r15) are not touched.

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	testq	%rdi, %rdi
	jle	.Lret

	leaq	-1(%rsi), %r8            # r8 = n-1 (exclusive upper bound of interior)

	movabsq	$0x4008000000000000, %rax  # bit pattern of 3.0
	movq	%rax, %xmm3
	unpcklpd	%xmm3, %xmm3         # xmm3 = {3.0, 3.0}

.Ltstep:
	movq	%rdx, %r9                # r9 = source = A
	movq	%rcx, %r10               # r10 = destination = B
	movl	$2, %r11d                # two half-sweeps per time step

.Lpass:
	movl	$1, %eax                 # i = 1

# Vector loop: handles i and i+1 while i+1 <= n-2, i.e. i+2 <= n-1
.Lvec:
	leaq	2(%rax), %rsi
	cmpq	%r8, %rsi
	jg	.Lscalar

	movupd	-8(%r9,%rax,8), %xmm0    # {src[i-1], src[i]}
	movupd	(%r9,%rax,8), %xmm1      # {src[i],   src[i+1]}
	movupd	8(%r9,%rax,8), %xmm2     # {src[i+1], src[i+2]}
	addpd	%xmm1, %xmm0             # (src[i-1] + src[i])
	addpd	%xmm2, %xmm0             # (src[i-1] + src[i]) + src[i+1]
	divpd	%xmm3, %xmm0             # / 3.0
	movupd	%xmm0, (%r10,%rax,8)     # dst[i], dst[i+1]
	addq	$2, %rax
	jmp	.Lvec

# Scalar tail: at most one element remains (i = n-2)
.Lscalar:
	cmpq	%r8, %rax
	jge	.Lpassend
	movsd	-8(%r9,%rax,8), %xmm0
	addsd	(%r9,%rax,8), %xmm0
	addsd	8(%r9,%rax,8), %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, (%r10,%rax,8)
	incq	%rax
	jmp	.Lscalar

.Lpassend:
	xchgq	%r9, %r10                # swap roles: next sweep reads what was written
	decl	%r11d
	jnz	.Lpass

	decq	%rdi
	jnz	.Ltstep

.Lret:
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
