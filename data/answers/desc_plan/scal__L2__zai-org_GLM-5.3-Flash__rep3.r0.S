# void scal(long n, double a, double *x)
# x[i] = a * x[i], in place
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# AVX (VEX-encoded only, avoids SSE/AVX transition penalties)

	.text
	.globl scal
scal:
	# ymm1 = broadcast of a into all 4 lanes (low lane also holds scalar a)
	vbroadcastsd %xmm0, %ymm1

	# r8 = number of full 4-element vector iterations
	movq   %rdi, %r8
	shrq   $2, %r8
	testq  %r8, %r8
	jz     .Ltail_setup

.Lmain:
	vmovupd (%rsi), %ymm2
	vmulpd  %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%rsi)
	addq    $32, %rsi
	decq    %r8
	jnz     .Lmain

.Ltail_setup:
	# r9 = n mod 4
	movq   %rdi, %r9
	andq   $3, %r9
	jz     .Ldone

.Ltail:
	vmovsd (%rsi), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, (%rsi)
	addq   $8, %rsi
	decq   %r9
	jnz    .Ltail

.Ldone:
	ret
