	.globl trmm
	.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	# Now stack is 16-byte aligned (6*8=48, 48 mod 16 = 0)

	movq %rdi, %r12        # m
	movq %rsi, %r13        # n
	movq %rdx, %r14        # A
	movq %rcx, %r15        # B

	# Broadcast alpha to all lanes of ymm1
	vbroadcastsd %xmm0, %ymm1

	# Outer loop: i = 0 to m-1
	xorq %rbx, %rbx        # i = 0
.Lrow_loop:
	cmpq %r12, %rbx
	jge .Ldone

	# Compute &B[i][0] in r8
	movq %r15, %r8
	movq %rbx, %rax
	imulq %r13, %rax       # i*n
	shlq $3, %rax
	addq %rax, %r8         # r8 = &B[i][0]

	# Scan over all columns j, multiply B[i][j] by alpha
	movq %r13, %rcx
	shrq $2, %rcx          # number of 4-element groups
	je .Linit_scalar_only
	movq %r8, %r9
.Linit_vec:
	vmovupd (%r9), %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r9)
	addq $32, %r9
	decq %rcx
	jnz .Linit_vec
.Linit_scalar_only:
	movq %r13, %rcx
	andq $3, %rcx          # n % 4
	je .Linit_done
	# r9 already points to element 4*(n/4)
.Linit_scalar:
	vmovsd (%r9), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vmovsd %xmm2, (%r9)
	addq $8, %r9
	decq %rcx
	jnz .Linit_scalar
.Linit_done:

	# For k = i+1 to m-1: B[i][j] += alpha * A[k][i] * B[k][j]
	leaq 1(%rbx), %r10     # k = i+1
	cmpq %r12, %r10
	jge .Lrow_done

.Lk_loop:
	# coeff = alpha * A[k][i]
	movq %r14, %rdx
	movq %r10, %rax
	imulq %r12, %rax       # k*m
	addq %rbx, %rax        # + i
	shlq $3, %rax
	addq %rax, %rdx        # rdx = &A[k][i]
	vmovsd (%rdx), %xmm3
	vmulsd %xmm0, %xmm3, %xmm3
	vbroadcastsd %xmm3, %ymm7   # ymm7 = coeff

	# rdx = &B[k][0]
	movq %r15, %rdx
	movq %r10, %rax
	imulq %r13, %rax       # k*n
	shlq $3, %rax
	addq %rax, %rdx        # rdx = &B[k][0]

	# r8 already = &B[i][0]
	# Vector update: B[i][0..n-1] += coeff * B[k][0..n-1]
	movq %r13, %rcx
	shrq $2, %rcx
	je .Lk_scalar_only
	movq %r8, %r9
	movq %rdx, %r11
.Lk_vec:
	vmovupd (%r9), %ymm4
	vmovupd (%r11), %ymm5
	vmulpd %ymm7, %ymm5, %ymm6
	vaddpd %ymm6, %ymm4, %ymm4
	vmovupd %ymm4, (%r9)
	addq $32, %r9
	addq $32, %r11
	decq %rcx
	jnz .Lk_vec
.Lk_scalar_only:
	movq %r13, %rcx
	andq $3, %rcx
	je .Lk_done
	# r9 and r11 already point to where vector loop left off
.Lk_scalar:
	vmovsd (%r9), %xmm4
	vmovsd (%r11), %xmm5
	vmulsd %xmm7, %xmm5, %xmm6
	vaddsd %xmm6, %xmm4, %xmm4
	vmovsd %xmm4, (%r9)
	addq $8, %r9
	addq $8, %r11
	decq %rcx
	jnz .Lk_scalar
.Lk_done:

	incq %r10
	cmpq %r12, %r10
	jl .Lk_loop

.Lrow_done:
	incq %rbx
	jmp .Lrow_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
