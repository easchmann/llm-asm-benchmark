	.text
	.globl	scal
scal:
# void scal(long n, double a, double *x)
# n  in %rdi
# a  in %xmm0 (low 64 bits)
# x  in %rdx
	vmovddup	%xmm0, %xmm0			# xmm0 = {a, a}          (AVX, no AVX2 needed)
	vinsertf128	$1, %xmm0, %ymm0, %ymm0		# ymm0 = {a, a, a, a}    (AVX)
							# xmm0 low double still holds scalar a
	cmp	$16, %rdi		# need at least 16 elements for the unrolled loop
	jb	.LphaseB

.LphaseA:
	vmovupd	   0(%rdx), %ymm1
	vmovupd	  32(%rdx), %ymm2
	vmovupd	  64(%rdx), %ymm3
	vmovupd	  96(%rdx), %ymm4
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm1,    0(%rdx)
	vmovupd	%ymm2,   32(%rdx)
	vmovupd	%ymm3,   64(%rdx)
	vmovupd	%ymm4,   96(%rdx)
	add	$128, %rdx
	sub	$16, %rdi
	cmp	$16, %rdi
	jae	.LphaseA

.LphaseB:
	cmp	$4, %rdi		# need at least 4 elements for one vector
	jb	.LphaseC

.LphaseB_loop:
	vmovupd	   0(%rdx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1,    0(%rdx)
	add	$32, %rdx
	sub	$4, %rdi
	cmp	$4, %rdi
	jae	.LphaseB_loop

.LphaseC:
	test	%rdi, %rdi
	je	.Ldone

.LphaseC_loop:
	movsd	   0(%rdx), %xmm1
	mulsd	%xmm0, %xmm1		# xmm0 still holds the original scalar in its low lane
	movsd	%xmm1,    0(%rdx)
	add	$8, %rdx
	sub	$1, %rdi
	jne	.LphaseC_loop

.Ldone:
	vzeroupper			# clear upper YMM bits to avoid AVX/SSE transition penalties
	ret
