	.globl trmm
	.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Parameters:
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	movq %rdi, %r12        # m
	movq %rsi, %r13        # n
	movq %rdx, %r14        # A
	movq %rcx, %r15        # B

	# Broadcast alpha to ymm1 for vector operations
	vbroadcastsd %xmm0, %ymm1

	# Outer loop over rows i = 0 to m-1
	xorq %rbx, %rbx        # i = 0
.Lrow_loop:
	cmpq %r12, %rbx
	jge .Ldone

	# Compute pointer to B[i][0]
	movq %r15, %rax
	movq %rbx, %rdx
	imulq %r13, %rdx
	shlq $3, %rdx
	addq %rdx, %rax        # rax = &B[i][0]

	# Initialize B[i][j] = alpha * B[i][j] for all j
	# First handle vector part (n/4 blocks of 4)
	movq %r13, %rcx
	shrq $2, %rcx
	je .Linit_scalar_only
	movq %rax, %r8
.Linit_vec:
	vmovupd (%r8), %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r8)
	addq $32, %r8
	decq %rcx
	jnz .Linit_vec
.Linit_scalar_only:
	# Handle remaining n % 4 columns
	movq %r13, %rcx
	andq $3, %rcx
	je .Linit_done
	movq %rax, %r8
.Linit_scalar:
	vmovsd (%r8), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vmovsd %xmm2, (%r8)
	addq $8, %r8
	decq %rcx
	jnz .Linit_scalar
.Linit_done:

	# Now for k = i+1 to m-1: B[i][j] += alpha * A[k][i] * B[k][j]
	leaq 1(%rbx), %r10     # k = i+1
	cmpq %r12, %r10
	jge .Lrow_done

.Lk_loop:
	# Compute coefficient = alpha * A[k][i]
	# A[k][i] is at A + (k*m + i)*8
	movq %r14, %rdx
	movq %r10, %rax
	imulq %r12, %rax
	addq %rbx, %rax
	shlq $3, %rax
	addq %rax, %rdx
	vmovsd (%rdx), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2   # ymm2 = coeff for all lanes

	# Compute pointer to B[k][0]
	movq %r15, %rdx
	movq %r10, %rax
	imulq %r13, %rax
	shlq $3, %rax
	addq %rax, %rdx

	# Compute pointer to B[i][0] again (since rax was clobbered)
	movq %r15, %r8
	movq %rbx, %rax
	imulq %r13, %rax
	shlq $3, %rax
	addq %rax, %r8

	# Vector update: B[i][0..n-1] += coeff * B[k][0..n-1]
	movq %r13, %rcx
	shrq $2, %rcx
	je .Lk_scalar_only
	movq %r8, %r9          # pointer to B[i]
	movq %rdx, %r11        # pointer to B[k]
.Lk_vec:
	vmovupd (%r9), %ymm3
	vmovupd (%r11), %ymm4
	vfmadd231pd %ymm2, %ymm4, %ymm3
	vmovupd %ymm3, (%r9)
	addq $32, %r9
	addq $32, %r11
	decq %rcx
	jnz .Lk_vec
.Lk_scalar_only:
	# Handle remaining n % 4 columns
	movq %r13, %rcx
	andq $3, %rcx
	je .Lk_done
	movq %r8, %r9
	movq %rdx, %r11
.Lk_scalar:
	vmovsd (%r9), %xmm3
	vmovsd (%r11), %xmm4
	vmulsd %xmm2, %xmm4, %xmm5
	vaddsd %xmm5, %xmm3, %xmm3
	vmovsd %xmm3, (%r9)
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
	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
