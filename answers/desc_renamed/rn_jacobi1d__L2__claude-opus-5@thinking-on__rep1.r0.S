	.text
	.globl	avg3_sweeps
	.type	avg3_sweeps,@function

# void avg3_sweeps(double *w, long reps, double *u, long len)
#   rdi = w, rsi = reps, rdx = u, rcx = len
avg3_sweeps:
	mov	%rcx, %r8		# m = len - 2  (number of interior points)
	sub	$2, %r8
	jle	.Ldone			# nothing to do (cannot happen: len >= 3)

	lea	(%rsi,%rsi), %r9	# total sweeps = 2 * reps
	test	%r9, %r9
	jle	.Ldone

	mov	%rdx, %r10		# src = u
	mov	%rdi, %r11		# dst = w
	vbroadcastsd	.LC3(%rip), %ymm3	# { 3.0, 3.0, 3.0, 3.0 }

	.p2align 4
.Lsweep:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3   for i = 1 .. m
	mov	%r10, %rsi		# p -> src[i-1], starts at src[0]
	lea	8(%r11), %rdi		# q -> dst[i],   starts at dst[1]
	mov	%r8, %rax		# remaining interior points

	cmp	$8, %rax
	jb	.Lblk4

	.p2align 4
.Lvec8:
	vmovupd	(%rsi), %ymm0
	vmovupd	8(%rsi), %ymm1
	vmovupd	16(%rsi), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0		# src[i-1] + src[i]
	vaddpd	%ymm2, %ymm0, %ymm0		# + src[i+1]
	vdivpd	%ymm3, %ymm0, %ymm0		# / 3

	vmovupd	32(%rsi), %ymm4
	vmovupd	40(%rsi), %ymm5
	vmovupd	48(%rsi), %ymm6
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vdivpd	%ymm3, %ymm4, %ymm4

	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm4, 32(%rdi)

	add	$64, %rsi
	add	$64, %rdi
	sub	$8, %rax
	cmp	$8, %rax
	jae	.Lvec8

.Lblk4:
	cmp	$4, %rax
	jb	.Ltail
	vmovupd	(%rsi), %ymm0
	vmovupd	8(%rsi), %ymm1
	vmovupd	16(%rsi), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	add	$32, %rsi
	add	$32, %rdi
	sub	$4, %rax

.Ltail:
	test	%rax, %rax
	jz	.Lswap

	.p2align 4
.Ltailloop:
	vmovsd	(%rsi), %xmm0			# src[i-1]
	vaddsd	8(%rsi), %xmm0, %xmm0		# + src[i]
	vaddsd	16(%rsi), %xmm0, %xmm0		# + src[i+1]
	vdivsd	%xmm3, %xmm0, %xmm0		# / 3
	vmovsd	%xmm0, (%rdi)
	add	$8, %rsi
	add	$8, %rdi
	dec	%rax
	jnz	.Ltailloop

.Lswap:
	xchg	%r10, %r11			# src <-> dst for next sweep
	dec	%r9
	jnz	.Lsweep

.Ldone:
	vzeroupper
	ret
	.size	avg3_sweeps,.-avg3_sweeps

	.section .rodata
	.align	8
.LC3:
	.double	3.0

	.section .note.GNU-stack,"",@progbits
