	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   n -> rdi, x -> rsi, a -> xmm0

scal:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a}

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4 (end of vector part)
	xorl	%ecx, %ecx			# i = 0

.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lvec_done
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec_loop
.Lvec_done:

.Lscal_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	addq	$1, %rcx
	jmp	.Lscal_loop
.Ldone:

	vzeroupper
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
