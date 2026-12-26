# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# SysV x86-64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
# Uses SSE2 scalar double arithmetic only. Allocates a temporary
# array of c[] values on the stack (no calls are made).

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

spark_shockdetect:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = q
	mov	%rdx, %r14		# r14 = shock
	# xmm0 = tiny (not modified below)

	# Allocate (n+2) doubles on the stack, rounded up to 16 bytes.
	lea	2(%r12), %rax
	shl	$3, %rax
	add	$15, %rax
	and	$-16, %rax
	sub	%rax, %rsp
	mov	%rsp, %r15		# r15 = c buffer; cbuf[k] holds c of cell j = k-1

	# Constants
	movabs	$0x3FE0000000000000, %rax	# 0.5
	movq	%rax, %xmm8
	movabs	$0xBFB999999999999A, %rax	# -0.1
	movq	%rax, %xmm9
	movabs	$0x7FFFFFFFFFFFFFFF, %rax	# absolute-value mask
	movq	%rax, %xmm10

	# ---- Phase 1: c[j] for j = -1 .. n (k = 0 .. n+1) ----
	xor	%ebx, %ebx		# rbx = k
.Lc_loop:
	lea	2(%r12), %rax
	cmp	%rax, %rbx
	jae	.Lc_done
	mov	%rbx, %rax
	imul	$56, %rax, %rax		# cell k data at q + 56*k
	add	%r13, %rax
	movsd	40(%rax), %xmm1		# gamma
	movsd	32(%rax), %xmm2		# p
	mulsd	%xmm2, %xmm1		# gamma*p
	movsd	(%rax), %xmm3		# rho
	maxsd	%xmm0, %xmm3		# max(rho, tiny)
	divsd	%xmm3, %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, (%r15,%rbx,8)
	inc	%rbx
	jmp	.Lc_loop
.Lc_done:

	# ---- Phase 2: shock detection for cells i = 0 .. n-1 (k = i+1 = 1 .. n) ----
	mov	$1, %ebx		# rbx = k
.Lm_loop:
	cmp	%r12, %rbx
	jg	.Lm_done

	mov	%rbx, %rax
	imul	$56, %rax, %rax
	lea	(%r13,%rax), %rcx	# rcx = center cell data pointer
	# Neighbour offsets: left cell = -56, right cell = +56
	# p: left -24, center 32, right 88
	# u: left -48, center 64-56.. (center u at 8), right 64

	# pmin = min(p[i-1], p[i], p[i+1])
	movsd	-24(%rcx), %xmm4
	minsd	32(%rcx), %xmm4
	minsd	88(%rcx), %xmm4
	mulsd	%xmm8, %xmm4		# xmm4 = 0.5 * pmin

	# grad = |0.5 * (p[i+1] - p[i-1])|
	movsd	88(%rcx), %xmm6
	subsd	-24(%rcx), %xmm6
	mulsd	%xmm8, %xmm6
	andpd	%xmm10, %xmm6

	# cmin = min(c[i-1], c[i], c[i+1]); xmm5 = -(0.1 * cmin)
	movsd	-8(%r15,%rbx,8), %xmm5
	minsd	(%r15,%rbx,8), %xmm5
	minsd	8(%r15,%rbx,8), %xmm5
	mulsd	%xmm9, %xmm5		# xmm5 = -0.1 * cmin = -(0.1*cmin)

	# div = 0.5 * (u[i+1] - u[i-1])
	movsd	64(%rcx), %xmm11
	subsd	-48(%rcx), %xmm11
	mulsd	%xmm8, %xmm11

	# cond1: grad >= 0.5*pmin   (comisd src,dst: flags from dst vs src)
	comisd	%xmm4, %xmm6
	setae	%al			# CF=0 only when ordered and dst>=src
	# cond2: -(0.1*cmin) >= div
	comisd	%xmm11, %xmm5
	setae	%dl
	andb	%dl, %al
	movzbq	%al, %rax
	mov	%rax, -8(%r14,%rbx,8)	# shock[k-1] = result

	inc	%rbx
	jmp	.Lm_loop
.Lm_done:

	# Epilogue: restore stack pointer to saved-register area and return
	lea	-40(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	spark_shockdetect, .-spark_shockdetect

	.section	.note.GNU-stack,"",@progbits
