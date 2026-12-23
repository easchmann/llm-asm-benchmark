	.file	"scal.S"
	.text
	.globl	scal
	.type	scal, @function
scal:
	# Inputs: rdi = n, rsi = x, xmm0 = a
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = a,a,a,a  (xmm0 keeps a)

	test	%rdi, %rdi
	jle	.Ldone

	mov	%rdi, %rax
	and	$-4, %rax			# rax = n & -3 (element count for vector loop)
	xorl	%ecx, %ecx			# i = 0

	.p2align 4
.Lvec:
	cmp	%rax, %rcx
	jge	.Lscal				# vector part done
	vmovupd	(%rsi,%rcx,8), %ymm2		# ymm2 = x[i..i+3]  (unaligned)
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rcx,8)
	add	$4, %rcx
	jmp	.Lvec

	.p2align 4
.Lscal:
	cmp	%rdi, %rcx
	jge	.Ldone				# tail done
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm2	# x[i] = a * x[i]
	vmovsd	%xmm2, (%rsi,%rcx,8)
	inc	%rcx
	jmp	.Lscal

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
