# axpy: y[i] = a * x[i] + y[i], for i in [0, n)
# GNU assembler, AT&T syntax, x86-64 System V
# Uses AVX (vmovupd/vmulpd/vaddpd, vbroadcastsd) and AVX-encoded scalar ops.

	.text
	.globl axpy
	.type axpy, @function
axpy:
	# Inputs: rdi = n, xmm0 = a, rsi = x, rdx = y
	# Broadcast a to all lanes of ymm0 once.
	vbroadcastsd %xmm0, %ymm0

	# Split n: r10 = n & ~3 (multiple-of-4 vector count), rcx = n & 3 (tail)
	movq %rdi, %rax
	movq %rax, %r10
	andq $~3, %r10
	andq $3, %rax
	movq %rax, %rcx

	# Main vector loop: 4 doubles per iteration (guard against zero count)
	testq %r10, %r10
	je .Ltail
.Lvec_loop:
	vmovupd (%rsi), %ymm1          # load 4 doubles from x
	vmovupd (%rdx), %ymm2          # load 4 doubles from y
	vmulpd  %ymm0, %ymm1, %ymm1    # a * x
	vaddpd  %ymm1, %ymm2, %ymm2    # a*x + y
	vmovupd %ymm2, (%rdx)          # store back to y
	addq    $32, %rsi
	addq    $32, %rdx
	subq    $4, %r10
	jne     .Lvec_loop

.Ltail:
	# Scalar tail: 0..3 remaining elements (guard against zero count)
	testq %rcx, %rcx
	je .Ldone
.Lscal_loop:
	vmovsd (%rsi), %xmm1           # load 1 double from x
	vmovsd (%rdx), %xmm2           # load 1 double from y
	vmulsd %xmm0, %xmm1, %xmm1     # a * x
	vaddsd %xmm1, %xmm2, %xmm1     # a*x + y
	vmovsd %xmm1, (%rdx)           # store back to y
	addq   $8, %rsi
	addq   $8, %rdx
	decq   %rcx
	jne    .Lscal_loop

.Ldone:
	vzeroupper
	ret
	.size axpy, .-axpy
