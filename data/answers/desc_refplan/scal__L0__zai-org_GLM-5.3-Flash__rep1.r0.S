# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
#
# for (long i = 0; i < n; i++)
#     x[i] = a * x[i];
#
# Vector loop: 4 doubles at a time (AVX, 256-bit).
# Scalar loop: remaining 0-3 elements.

	.text
	.globl scal
scal:
	# rcx = element index i
	xor	%ecx, %ecx

	# rax = n & -4  (end index of vector part)
	mov	%rdi, %rax
	and	$-4, %rax

	# ymm0 = broadcast of a into all four lanes
	vbroadcastsd %xmm0, %ymm0

	# If n < 4, skip the vector loop entirely.
	cmp	%rax, %rcx
	je	.Lscalar

.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	add	$4, %rcx
	cmp	%rax, %rcx
	jb	.Lvector

.Lscalar:
	# Tail: x[i] = x[i] * a for i = (n & -4) .. n-1
	cmp	%rdi, %rcx
	jae	.Ldone

.Lscalar_loop:
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	inc	%rcx
	cmp	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
