	.text
	.globl jacobi1d
	.p2align 4, 0x90
	.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V ABI args:
#   edi/rsi/rdx/rcx = tsteps, n, A, B

jacobi1d:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r14        # r14 = tsteps
	movq %rsi, %r15        # r15 = n
	movq %rdx, %rbx        # rbx = A
	movq %rcx, %r12        # r12 = B

	testq %r14, %r14
	jle .Ldone

	vbroadcastsd .Ldiv3(%rip), %ymm14   # ymm14 = 1/3.0 (4 copies)
	leaq -2(%r15), %r13                # r13 = n-2 (last valid interior index)

.Ltstep_loop:
	# ---- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2 ----
	movq $1, %r8           # i = 1

	# Vectorized / scalar
.Lpass1_loop:
	movq %r13, %r9
	subq %r8, %r9          # r9 = n-2 - i
	cmpq $4, %r9
	jl .Lpass1_scalar

	vmovupd -8(%rbx,%r8,8), %ymm0   # A[i-1 .. i+2]
	vmovupd (%rbx,%r8,8), %ymm1     # A[i .. i+3]
	vmovupd 8(%rbx,%r8,8), %ymm2    # A[i+1 .. i+4]
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vmulpd %ymm14, %ymm0, %ymm0
	vmovupd %ymm0, (%r12,%r8,8)     # B[i .. i+3]
	addq $4, %r8
	jmp .Lpass1_loop

.Lpass1_scalar:
	cmpq %r13, %r8
	jg .Lpass1_done
	movsd -8(%rbx,%r8,8), %xmm0
	addsd (%rbx,%r8,8), %xmm0
	addsd 8(%rbx,%r8,8), %xmm0
	mulsd .Ldiv3(%rip), %xmm0
	movsd %xmm0, (%r12,%r8,8)
	incq %r8
	jmp .Lpass1_scalar

.Lpass1_done:
	# ---- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 ----
	movq $1, %r8

.Lpass2_loop:
	movq %r13, %r9
	subq %r8, %r9
	cmpq $4, %r9
	jl .Lpass2_scalar

	vmovupd -8(%r12,%r8,8), %ymm0
	vmovupd (%r12,%r8,8), %ymm1
	vmovupd 8(%r12,%r8,8), %ymm2
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vmulpd %ymm14, %ymm0, %ymm0
	vmovupd %ymm0, (%rbx,%r8,8)
	addq $4, %r8
	jmp .Lpass2_loop

.Lpass2_scalar:
	cmpq %r13, %r8
	jg .Lpass2_done
	movsd -8(%r12,%r8,8), %xmm0
	addsd (%r12,%r8,8), %xmm0
	addsd 8(%r12,%r8,8), %xmm0
	mulsd .Ldiv3(%rip), %xmm0
	movsd %xmm0, (%rbx,%r8,8)
	incq %r8
	jmp .Lpass2_scalar

.Lpass2_done:
	decq %r14
	jg .Ltstep_loop

	vzeroupper

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	retq

.size jacobi1d, .-jacobi1d

	.section .rodata
	.p2align 3
.Ldiv3:
	.double 0.33333333333333333333333333333333
