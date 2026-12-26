	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
	.p2align	4
scal:
	# SysV AMD64: n -> %rdi, a -> %xmm0, x -> %rsi
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a}; xmm0 low lane still holds a

	xorl	%ecx, %ecx			# i = 0 (element index, monotonic across all stages)

	# ---- Stage A: 16 doubles (128 bytes) per iteration, up to n16 = n & ~15 ----
	movq	%rdi, %rdx
	andq	$-16, %rdx			# n16
	cmpq	%rdx, %rcx
	jae	.Lstage_b
	.p2align	4
.Lloop_a:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	vmovupd	32(%rsi,%rcx,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, 32(%rsi,%rcx,8)
	vmovupd	64(%rsi,%rcx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, 64(%rsi,%rcx,8)
	vmovupd	96(%rsi,%rcx,8), %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, 96(%rsi,%rcx,8)
	addq	$16, %rcx
	cmpq	%rdx, %rcx
	jb	.Lloop_a

	# ---- Stage B: 4 doubles (32 bytes) per iteration, up to n4 = n & ~3 ----
.Lstage_b:
	movq	%rdi, %rax
	andq	$-4, %rax			# n4
	cmpq	%rax, %rcx
	jae	.Lstage_c
	.p2align	4
.Lloop_b:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lloop_b

	# ---- Stage C: 1 double per iteration, up to n ----
.Lstage_c:
	cmpq	%rdi, %rcx
	jae	.Ldone
	.p2align	4
.Lloop_c:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lloop_c

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
