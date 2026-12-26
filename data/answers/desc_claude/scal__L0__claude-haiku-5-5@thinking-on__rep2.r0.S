	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
#   rax = i (loop index)
#   r8  = n & ~7  (end of 8-wide blocks)
#   r9  = n & ~3  (end of 4-wide blocks)

scal:
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = {a, a, a, a}

	movq	%rdi, %r8
	andq	$-8, %r8
	movq	%rdi, %r9
	andq	$-4, %r9

	xorl	%eax, %eax

# ---- 8 doubles per iteration ----
.Lloop8:
	cmpq	%r8, %rax
	jge	.Lloop4_check
	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	32(%rsi,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm2, (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	addq	$8, %rax
	addq	$8, %rax
	jmp	.Lloop8

# ---- one extra 4-wide block if present ----
.Lloop4_check:
	cmpq	%r9, %rax
	jge	.Ltail
	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax

# ---- scalar tail (0..3 elements) ----
.Ltail:
	cmpq	%rdi, %rax
	jge	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	incq	%rax
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
