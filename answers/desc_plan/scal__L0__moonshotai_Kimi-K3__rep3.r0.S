	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
# for (long i = 0; i < n; i++) x[i] = a * x[i];
#
# Strategy: broadcast a into ymm0, process 4 doubles per AVX iteration,
# then cover the 0-3 element tail with one optional 128-bit step (n bit 1)
# and one optional scalar step (n bit 0). No callee-saved regs touched.
scal:
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = {a,a,a,a} (AVX2 reg-src broadcast;
					# pure-AVX fallback: vunpcklpd %xmm0,%xmm0,%xmm0
					# then vinsertf128 $1, %xmm0, %ymm0, %ymm0)
	movq	%rdi, %rcx
	andq	$-4, %rcx		# rcx = n rounded down to a multiple of 4
	xorl	%eax, %eax		# rax = i = 0 (element index)

# Main loop: while (i < rcx) scale x[i..i+3].
.Lloop:
	cmpq	%rcx, %rax		# i < rcx ?
	jae	.Ltail128		# unsigned: i is small and non-negative
	vmulpd	(%rsi,%rax,8), %ymm0, %ymm1	# ymm1 = a * x[i..i+3]
	vmovupd	%ymm1, (%rsi,%rax,8)	# x[i..i+3] = ymm1 (in place)
	addq	$4, %rax
	jmp	.Lloop

# Tail step 1: if bit 1 of n set, remainder is 2 or 3 => handle 2 elements.
.Ltail128:
	testl	$2, %edi
	je	.Ltail64
	vmulpd	(%rsi,%rax,8), %xmm0, %xmm1	# xmm1 = a * x[i..i+1]
	vmovupd	%xmm1, (%rsi,%rax,8)
	addq	$2, %rax

# Tail step 2: if bit 0 of n set, remainder is 1 or 3 => handle 1 element.
.Ltail64:
	testl	$1, %edi
	je	.Ldone
	vmulsd	(%rsi,%rax,8), %xmm0, %xmm1	# xmm1 = a * x[i] (low lane)
	vmovsd	%xmm1, (%rsi,%rax,8)

.Ldone:
	vzeroupper			# avoid AVX/SSE transition penalties
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
