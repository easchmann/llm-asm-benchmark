# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# GNU assembler, AT&T syntax, System V x86-64 (Linux), AVX only (no AVX-512).
#
# Repeats tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are never written.
#
# Implementation notes:
# - Each "half-step" sweeps a source array (rdx) into a destination array
#   (rcx); the first half-step goes A->B, the second B->A, and the pointers
#   are swapped after every half-step. The total number of half-steps is
#   2 * tsteps (even), so after the loop rdx/rcx hold A/B again and no
#   copy-back is needed.
# - The interior sweep is split into a 4-wide ymm vector part and a scalar
#   remainder (at most 3 elements). Both parts perform exactly
#   (src[i-1] + src[i] + src[i+1]) / 3.0 in double precision, in the same
#   order, so vector and scalar results are bit-identical.
# - Vector part covers i = 1 .. 1 + ((n-2) & ~3) - 1, i.e. blocks of 4
#   starting at i = 1. The largest block handles i..i+3 with i+3 <= n-2 and
#   reads at most up to index i+4 <= n-1, so it never reads or writes past
#   the boundary element.
# - n = 3: (n-2)&~3 == 0, so only the scalar part runs (single element).

	.text
	.globl jacobi1d
	.type  jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	lea    (%rdi,%rdi), %rdi        # rdi = 2 * tsteps (number of half-steps)

	leaq   -1(%rsi), %r9            # r9 = n - 1 (end of interior, exclusive)
	leaq   -2(%rsi), %r8            # r8 = n - 2
	andq   $-4, %r8                 # r8 = (n-2) & ~3  (number of vector lanes)
	incq   %r8                      # r8 = 1 + ((n-2) & ~3): vector end index

	vmovupd .LC0(%rip), %ymm2       # ymm2 = {3.0, 3.0, 3.0, 3.0}

.Lhalf_step:
	# --- vector part: i = 1 .. r8-1, step 4 ---
	movq   $1, %rax
.Lvec_loop:
	cmpq   %r8, %rax
	jae    .Lscalar_loop

	vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
	vmovupd (%rdx,%rax,8), %ymm1    # src[i   .. i+3]
	vaddpd  %ymm1, %ymm0, %ymm0
	vmovupd 8(%rdx,%rax,8), %ymm1   # src[i+1 .. i+4]
	vaddpd  %ymm1, %ymm0, %ymm0
	vdivpd  %ymm2, %ymm0, %ymm0     # / 3.0
	vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]

	addq   $4, %rax
	jmp    .Lvec_loop

	# --- scalar remainder: i = r8 .. n-2 ---
.Lscalar_loop:
	cmpq   %r9, %rax
	jae    .Lswap

	vmovsd  -8(%rdx,%rax,8), %xmm0        # src[i-1]
	vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   # + src[i]
	vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  # + src[i+1]
	vdivsd  %xmm2, %xmm0, %xmm0           # / 3.0 (low lane of ymm2 == 3.0)
	vmovsd  %xmm0, (%rcx,%rax,8)          # dst[i]

	incq   %rax
	jmp    .Lscalar_loop

	# --- swap source and destination, next half-step ---
.Lswap:
	xchgq  %rdx, %rcx
	decq   %rdi
	jne    .Lhalf_step

	vzeroupper
	ret
	.size jacobi1d, . - jacobi1d

	.section .rodata
	.align 32
.LC0:
	.double 3.0
	.double 3.0
	.double 3.0
	.double 3.0
