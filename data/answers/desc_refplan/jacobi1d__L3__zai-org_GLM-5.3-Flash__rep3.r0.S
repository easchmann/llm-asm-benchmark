# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# GNU C (System V x86-64, Linux), AT&T syntax, AVX only (no AVX-512).
#
# Repeats tsteps times:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are never written.
#
# Implementation notes:
# - Each "half-step" sweeps a source array (rdx) into a destination array
#   (rcx); the first half-step goes A->B, the second B->A, and the source /
#   destination pointers are swapped after every half-step. Since the total
#   number of half-steps is 2 * tsteps (even), after the loop rdx/rcx hold
#   A/B again and no copy-back is needed.
# - The interior sweep is split into a 4-wide ymm vector part and a scalar
#   remainder (at most 3 elements). Both parts perform exactly
#   (src[i-1] + src[i] + src[i+1]) / 3.0 in double precision, in the same
#   order, so vector and scalar results are bit-identical.
# - Vector part covers i = 1 .. 1 + ((n-2) & ~3) - 1, i.e. blocks of 4
#   starting at i = 1. The largest block handles i..i+3 with i+3 <= n-2 and
#   reads at most up to index i+4 <= n-1, so it never reads or writes past
#   the boundary element.

	.text
	.globl jacobi1d
	.type  jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	lea    rdi, [rdi + rdi]        # rdi = 2 * tsteps (number of half-steps)

	mov    r9, rsi                 # r9 = n - 1 (end of interior, exclusive)
	sub    r9, 1

	mov    r8, rsi
	sub    r8, 2                   # r8 = n - 2
	and    r8, -4                  # r8 = (n-2) & ~3  (number of vector lanes)
	add    r8, 1                   # r8 = 1 + ((n-2) & ~3): vector end index

	vmovupd ymm2, [rip .LC0]       # ymm2 = {3.0, 3.0, 3.0, 3.0}

.Lhalf_step:
	# --- vector part: i = 1 .. r8-1, step 4 ---
	mov    rax, 1
.Lvec_loop:
	cmp    rax, r8
	jae    .Lscalar_loop

	vmovupd ymm0, [rdx + rax*8 - 8]   # src[i-1 .. i+2]
	vmovupd ymm1, [rdx + rax*8]       # src[i   .. i+3]
	vaddpd  ymm0, ymm0, ymm1
	vmovupd ymm1, [rdx + rax*8 + 8]   # src[i+1 .. i+4]
	vaddpd  ymm0, ymm0, ymm1
	vdivpd  ymm0, ymm0, ymm2          # / 3.0
	vmovupd [rcx + rax*8], ymm0       # dst[i .. i+3]

	add    rax, 4
	jmp    .Lvec_loop

	# --- scalar remainder: i = r8 .. n-2 ---
.Lscalar_loop:
	cmp    rax, r9
	jae    .Lswap

	vmovsd  xmm0, [rdx + rax*8 - 8]   # src[i-1]
	vaddsd  xmm0, xmm0, [rdx + rax*8]     # + src[i]
	vaddsd  xmm0, xmm0, [rdx + rax*8 + 8] # + src[i+1]
	vdivsd  xmm0, xmm0, xmm2          # / 3.0
	vmovsd  [rcx + rax*8], xmm0       # dst[i]

	inc    rax
	jmp    .Lscalar_loop

	# --- swap source and destination, next half-step ---
.Lswap:
	xchg   rdx, rcx
	dec    rdi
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
