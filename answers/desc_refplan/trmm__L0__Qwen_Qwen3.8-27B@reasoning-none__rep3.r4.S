	.text
	.globl trmm
	.type trmm, @function
trmm:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rdi, %r13          # r13 = m
	movq    %rsi, %r14          # r14 = n
	movq    %r14, %r12
	andq    $-4, %r12           # r12 = n & ~3 (vector portion count)
	vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha broadcast (double)

	movl    $0, %r9d            # i = 0
.Louter:
	cmpq    %r13, %r9
	jae     .Ldone

	# Compute pointer to row i of B: B + i*n*8
	movq    %r14, %rax
	imulq   %r9, %rax
	salq    $3, %rax
	leaq    (%rcx,%rax), %r8    # r8 = &B[i*n]

	# k starts at i+1
	movq    %r9, %r11
	incq    %r11

	# First A[k][i] where k = i+1: A + ((i+1)*m + i)*8
	# Compute (i+1)*m + i
	movq    %r11, %rax
	imulq   %r13, %rax
	addq    %r9, %rax
	salq    $3, %rax
	leaq    (%rdx,%rax), %r15   # r15 = &A[(i+1)*m + i]

.Lkloop:
	cmpq    %r13, %r11
	jae     .Lscale

	# Load A[k][i] and broadcast to ymm2
	vmovsd  (%r15), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# Compute pointer to row k of B: B + k*n*8
	movq    %r14, %rax
	imulq   %r11, %rax
	salq    $3, %rax
	leaq    (%rcx,%rax), %r10   # r10 = &B[k*n]

	# Vector part: j = 0, 4, 8, ..., r12-1
	movq    $0, %rax
.Lkvec:
	cmpq    %r12, %rax
	jae     .Lkscale
	vmovupd (%r10,%rax,8), %ymm3
	vmulpd  %ymm2, %ymm3, %ymm3
	vaddpd  (%r8,%rax,8), %ymm3, %ymm3
	vmovupd %ymm3, (%r8,%rax,8)
	addq    $4, %rax
	jmp     .Lkvec

.Lkscale:
	# Scalar tail: j = r12, r12+1, ..., n-1
	movq    %r12, %rax
	cmpq    %r14, %rax
	je      .Lknext
.Lkscal:
	vmovsd  (%r10,%rax,8), %xmm3
	vmulsd  %xmm2, %xmm3, %xmm3
	vaddsd  (%r8,%rax,8), %xmm3, %xmm3
	vmovsd  %xmm3, (%r8,%rax,8)
	addq    $1, %rax
	cmpq    %r14, %rax
	jb      .Lkscal
.Lknext:
	# Advance to next k: A[k+1][i] = A[k][i] + m*8
	addq    %r13, %r15
	salq    $3, %r15
	incq    %r11
	jmp     .Lkloop

.Lscale:
	# Scale row i by alpha
	movq    $0, %rax
.Lsvec:
	cmpq    %r12, %rax
	jae     .Lsscale
	vmovupd (%r8,%rax,8), %ymm3
	vmulpd  %ymm0, %ymm3, %ymm3
	vmovupd %ymm3, (%r8,%rax,8)
	addq    $4, %rax
	jmp     .Lsvec

.Lsscale:
	movq    %r12, %rax
	cmpq    %r14, %rax
	je      .Lnext
.Lsscal:
	vmovsd  (%r8,%rax,8), %xmm3
	vmulsd  %ymm0, %xmm3, %xmm3
	vmovsd  %xmm3, (%r8,%rax,8)
	addq    $1, %rax
	cmpq    %r14, %rax
	jb      .Lsscal
.Lnext:
	incq    %r9
	jmp     .Louter

.Ldone:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret
	.size trmm, .-trmm
