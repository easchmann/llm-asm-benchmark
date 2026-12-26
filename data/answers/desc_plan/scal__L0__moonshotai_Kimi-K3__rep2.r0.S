	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
# Scales x[0..n-1] in place by a.
# Uses no callee-saved registers, no stack, no calls.

scal:
	# broadcast a into all 4 lanes of ymm0 (reg 0, so xmm0 view = [a,a])
	vbroadcastsd	%xmm0, %ymm0

	xorl	%eax, %eax		# i = 0
	movq	%rdi, %rcx
	andq	$-16, %rcx		# rcx = n16 = n & -16 (limit of main loop)
	movq	%rdi, %rdx
	andq	$-4, %rdx		# rdx = n4 = n & -4  (limit of vector loop)

	# ---- Loop A: 16 doubles (128 bytes) per iteration ----
.LloopA:
	cmpq	%rcx, %rax
	jae	.LloopA_done
	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax,8)
	vmovupd	32(%rsi,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, 32(%rsi,%rax,8)
	vmovupd	64(%rsi,%rax,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, 64(%rsi,%rax,8)
	vmovupd	96(%rsi,%rax,8), %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, 96(%rsi,%rax,8)
	addq	$16, %rax
	jmp	.LloopA
.LloopA_done:

	# ---- Loop B: 4 doubles (32 bytes) per iteration, runs 0-3 times ----
.LloopB:
	cmpq	%rdx, %rax
	jae	.LloopB_done
	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.LloopB
.LloopB_done:

	# ---- Tail: n & 3 remaining elements (0..3), no loop ----
	testq	$2, %rdi
	je	.Ltail1
	vmovupd	(%rsi,%rax,8), %xmm1	# 2 elements (16 bytes)
	vmulpd	%xmm0, %xmm1, %xmm1	# xmm0 = low half of broadcast = [a,a]
	vmovupd	%xmm1, (%rsi,%rax,8)
	addq	$2, %rax
.Ltail1:
	testq	$1, %rdi
	je	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm1	# 1 element (8 bytes)
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rax,8)
.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
