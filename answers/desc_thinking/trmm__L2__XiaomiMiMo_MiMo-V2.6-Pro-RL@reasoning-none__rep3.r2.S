	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
# B := alpha * A^T * B, A unit lower triangular (m x m), B (m x n), row-major.
# Row i := alpha * (B[i,:] + sum_{k=i+1..m-1} A[k][i] * B[k,:])  (B orig here)
# Outer loop over k: scale row k by alpha; accumulate into rows i<k using A[k][i].
trmm:
	movq	%rdi, %r8               # r8 = m
	movq	%rsi, %r9               # r9 = n
	shlq	$3, %rdi                # rdi = m*8  (A row stride)
	shlq	$3, %rsi                # rsi = n*8  (B row stride)

	vbroadcastsd %xmm0, %xmm2     # xmm2 = alpha x4 (SSE only, 128-bit)

	xorq	%r10, %r10              # r10 = k = 0
.Lk_loop:
	cmpq	%r8, %r10
	jge	.Lk_exit

	pushq	%rbx
	movq	%r10, %rax
	imulq	%rsi, %rax              # k * (n*8)
	leaq	(%rcx, %rax), %r11      # r11 = &B[k][0]
	movq	%r10, %rax
	imulq	%rdi, %rax              # k * (m*8)
	leaq	(%rdx, %rax), %r12      # r12 = &A[k][0]

	# ---------- scale row k by alpha ----------
	movq	%r9, %rbx               # rbx = full n counter
	movq	%r11, %rax
.Lscale_loop:
	vmovupd	(%rax), %xmm0
	vmulpd	%xmm2, %xmm0, %xmm0
	vmovupd	%xmm0, (%rax)
	addq	$32, %rax
	subq	$4, %rbx
	jge	.Lscale_loop
.Lscale_tail:                      # handle n % 4 remaining elements
	movq	%r9, %rbx
	andq	$3, %rbx
	testq	%rbx, %rbx
	jz	.Lscale_done
	movq	%rax, %r13
	subq	$32, %r13               # r13 = &B[k][0] + 32*floor(n/4)
.Lscale_tail_loop:
	vmovsd	0(%r13), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r13)
	addq	$8, %r13
	decq	%rbx
	jnz	.Lscale_tail_loop
.Lscale_done:

	# ---------- accumulate: rows i = 0..k-1 ----------
	xorq	%r13, %r13              # r13 = i = 0
.Li_loop:
	cmpq	%r10, %r13
	jge	.Li_done

	vmovsd	(%r12, %r13, 8), %xmm1  # xmm1 = A[k][i]
	vbroadcastsd %xmm1, %xmm3     # xmm3 = aik x4

	movq	%r9, %rbx               # full n counter
	movq	%r13, %rax
	imulq	%rsi, %rax
	leaq	(%rcx, %rax), %rax      # rax = &B[i][0]
	movq	%r11, %rbp              # rbp = &B[k][0] (read cursor)
	movq	%rax, %rbx              # write cursor... reuse
	movq	%r9, %rbp               # full n counter
	movq	%rax, %r14              # r14 = &B[i][0]
.Lupd_loop:
	movq	%rbp, %rbx
	subq	$4, %rbp
	vmovupd	(%r11), %xmm0
	addq	$32, %r11
	vmulpd	%xmm3, %xmm0, %xmm0
	vaddpd	(%rax), %xmm0, %xmm0
	vmovupd	%xmm0, (%rax)
	addq	$32, %rax
	cmpq	$4, %rbx
	jg	.Lupd_loop

	# tail for this row (n % 4)
	movq	%r9, %rbx
	andq	$3, %rbx
	testq	%rbx, %rbx
	jz	.Lupd_done
.Lupd_tail_loop:
	vmovsd	(%r11), %xmm0
	addq	$8, %r11
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%rbx
	jnz	.Lupd_tail_loop

.Lupd_done:
	incq	%r13
	jmp	.Li_loop

.Li_done:
	popq	%rbx
	incq	%r10
	jmp	.Lk_loop

.Lk_exit:
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
