# jacobi1d: 1-D Jacobi stencil, x86-64 System V, GNU as (AT&T syntax)
#   void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Register use:
#   rdi = tsteps (outer loop counter)
#   rsi = n (only used during setup)
#   rdx = A, rcx = B
#   r8  = n-1 (scalar loop exclusive bound)
#   rax = n-5 (vector loop threshold: vector body runs while i <= n-5)
#   r9  = i
#   r10/r11 are the src/dst pointers in the macro (set to rdx/rcx by the caller)
#   ymm7 = {3.0, 3.0, 3.0, 3.0}
#
# Each sweep reads only the source array and writes only the destination
# array, so the four lanes are independent. Each lane computes
# (left + mid) + right and then divides by 3.0, the same operation order
# and rounding as the C reference, so results are bit-identical.

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# SWEEP src, dst
#   for (i = 1; i < n-1; i++) dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0;
	.macro SWEEP src, dst
	movq	$1, %r9
1:
	cmpq	%rax, %r9              # i > n-5 ?  then no full 4-wide block left
	jg	2f
	vmovupd	-8(\src,%r9,8), %ymm0  # src[i-1 .. i+2]
	vaddpd	(\src,%r9,8), %ymm0, %ymm0   # + src[i .. i+3]
	vaddpd	8(\src,%r9,8), %ymm0, %ymm0  # + src[i+1 .. i+4]
	vdivpd	%ymm7, %ymm0, %ymm0    # / 3.0
	vmovupd	%ymm0, (\dst,%r9,8)    # dst[i .. i+3]
	addq	$4, %r9
	jmp	1b
2:
	cmpq	%r8, %r9               # i >= n-1 ?  done
	jge	3f
	vmovsd	-8(\src,%r9,8), %xmm0
	vaddsd	(\src,%r9,8), %xmm0, %xmm0
	vaddsd	8(\src,%r9,8), %xmm0, %xmm0
	vdivsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (\dst,%r9,8)
	incq	%r9
	jmp	2b
3:
	.endm

jacobi1d:
	testq	%rdi, %rdi
	jle	.Lret                  # tsteps <= 0: nothing to do

	leaq	-1(%rsi), %r8          # r8 = n-1
	leaq	-5(%rsi), %rax         # rax = n-5

	# 3.0 = 0x4008000000000000
	movabsq	$0x4008000000000000, %rax
	movq	%rax, %xmm7
	vbroadcastsd	%xmm7, %ymm7   # ymm7 = 3.0 in all four lanes
	leaq	-5(%rsi), %rax         # restore threshold (rax was reused above)

.Louter:
	SWEEP	%rdx, %rcx             # B[i] = f(A)
	SWEEP	%rcx, %rdx             # A[i] = f(B)
	decq	%rdi
	jnz	.Louter

	vzeroupper
.Lret:
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
