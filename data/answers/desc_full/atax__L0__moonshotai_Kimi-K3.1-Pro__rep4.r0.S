	.text
	.globl	atax
	.type	atax, @function
atax:
	# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	movq	%rdx, %r11              # current row of A
	movq	%rsi, %rdx
	andq	$-4, %rdx               # n rounded down to a multiple of 4

	# y[0:n] = 0
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero_vector:
	cmpq	%rdx, %rax
	jge	.Lzero_scalar
	vmovupd	%ymm0, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector
.Lzero_scalar:
	cmpq	%rsi, %rax
	jge	.Lzero_done
	vmovsd	%xmm0, (%r8,%rax,8)
	incq	%rax
	jmp	.Lzero_scalar

.Lzero_done:
	xorl	%r10d, %r10d            # i = 0

.Louter:
	cmpq	%rdi, %r10
	jge	.Ldone

	# Compute tmp[i] = dot(A[i,:], x).
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax              # j = 0
.Ldot_vector:
	cmpq	%rdx, %rax
	jge	.Ldot_reduce
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ldot_vector

.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ldot_scalar:
	cmpq	%rsi, %rax
	jge	.Ldot_done
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_scalar

.Ldot_done:
	vmovsd	%xmm0, (%r9,%r10,8)
	vbroadcastsd	%xmm0, %ymm0

	# y[j] += A[i,j] * tmp[i]
	xorl	%eax, %eax              # j = 0
.Ly_vector:
	cmpq	%rdx, %rax
	jge	.Ly_scalar
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r8,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Ly_vector

.Ly_scalar:
	cmpq	%rsi, %rax
	jge	.Lnext_row
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r8,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax,8)
	incq	%rax
	jmp	.Ly_scalar

.Lnext_row:
	leaq	(%r11,%rsi,8), %r11
	incq	%r10
	jmp	.Louter

.Ldone:
	vzeroupper
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
