	.globl trmm
	.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# - m: %rdi
# - n: %rsi
# - alpha: %xmm0
# - A: %rdx
# - B: %rcx

trmm:
	# Save callee-saved registers we will use
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp          # align stack

	movq %rdi, %r12        # m
	movq %rsi, %r13        # n
	movq %rdx, %r14        # A
	movq %rcx, %r15        # B

	# Scale elements by alpha first? We'll do alpha multiplication inside loops
	# We'll use ymm registers to do 4 elements at a time, so check for n >= 4 path.

	# For simplicity, compute the product row by row.

	# Outer loop over rows i = 0 .. m-1 of B
	xorq %rbx, %rbx        # i = 0
.Lrow_loop:
	cmpq %r12, %rbx
	jge .Ldone

	# For row i of B, we compute for each column j:
	# B[i,j] = alpha * ( A[i,i]*B[i,j] + sum_{k=i+1}^{m-1} A[k,i]*B[k,j] )
	# Since A is unit lower triangular (diag=1), A[i,i]=1.
	# So B[i,j] = alpha * ( B[i,j] + sum_{k>i} A[k,i]*B[k,j] )
	# That's a dot product over k from i+1 to m-1.

	# We'll compute using row-wise: for each i, we incrementally update B[i,:] using B[k,:] for k>i.

	# Approach: first compute alpha*B[i,j] into all columns j (vector)
	# then loop over k = i+1..m-1: for each column j: B[i,j] += alpha*A[k,i]*B[k,j]

	# Use r9 for i, r10 for k, and column loop with vectorization.

	# Let's compute pointer to row i in B: B + i*n*8
	movq %r15, %rax
	movq %rbx, %rdx
	imulq %r13, %rdx
	shlq $3, %rdx          # offset in bytes
	addq %rdx, %rax        # %rax = &B[i][0]

	# Vector length: n. We'll process 4 columns at a time.

	# First, load alpha broadcast
	vbroadcastsd %xmm0, %ymm1   # ymm1 = {alpha, alpha, alpha, alpha}

	# Copy row i scaled by alpha into temp? We'll update it directly.

	# First loop over columns j=0..n-1:: B[i][j] *= alpha (but we'll add later anyway)
	# Since diag=1, we can just write alpha*B[i][j] into B[i][j] initially.
	# We'll do that as a separate pass.

	movq %rax, %r8          # save base row pointer for updates (row i)
	movq %r13, %rcx         # n
	shrq $2, %rcx           # number of 4-wide blocks
	je .Lscalar_init       # if n<4, do scalar

	# Vector init: B[i][0..3] *= alpha
	movq %rax, %r9
	vxorpd %ymm0, %ymm0, %ymm0
.Linit_vec:
	vmovupd (%r9), %ymm2
	vmulpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r9)
	addq $32, %r9
	decq %rcx
	jnz .Linit_vec

.Lscalar_init:
	# Handle remaining n % 4 columns
	movq %r13, %rcx
	andq $3, %rcx
	je .Linit_done
	movq %rax, %r9
.Linit_scalar:
	vmovsd (%r9), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vmovsd %xmm2, (%r9)
	addq $8, %r9
	decq %rcx
	jnz .Linit_scalar

.Linit_done:

	# Now loop over k = i+1 .. m-1
	# For each k, compute scalar a = alpha * A[k,i], then do B[i][j] += a * B[k][j] for all j.

	leaq 1(%rbx), %r10      # k = i+1
	cmpq %r12, %r10
	jge .Lrow_done

.Lk_loop:
	# Compute coefficient: coeff = alpha * A[k,i]
	# A[k,i] is at A + (k*m + i) * 8
	movq %r14, %rdx
	movq %r10, %rax
	imulq %r12, %rax
	addq %rbx, %rax
	shlq $3, %rax
	addq %rax, %rdx         # &A[k][i]
	vmovsd (%rdx), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2  # ymm2 = {coeff, coeff, coeff, coeff}

	# pointer to B[k][0]
	movq %r15, %rdx
	movq %r10, %rax
	imulq %r13, %rax
	shlq $3, %rax
	addq %rax, %rdx

	# vectorized addition: for j=0; j+3<n; j+=4
	movq %r13, %rcx
	shrq $2, %rcx
	je .Lk_scalar

	movq %r8, %r9          # ptr to row i
	movq %rdx, %r11        # ptr to row k
.Lk_vec:
	vmovupd (%r9), %ymm3
	vmovupd (%r11), %ymm4
	vfmadd231pd %ymm2, %ymm4, %ymm3   # ymm3 = ymm3 + coeff*ymm4
	vmovupd %ymm3, (%r9)
	addq $32, %r9
	addq $32, %r11
	decq %rcx
	jnz .Lk_vec

.Lk_scalar:
	# remaining columns
	movq %r13, %rcx
	andq $3, %rcx
	je .Lk_done
	movq %r8, %r9
	movq %rdx, %r11
.Lk_scalarloop:
	vmovsd (%r9), %xmm3
	vmovsd (%r11), %xmm4
	vmulsd %xmm2, %xmm4, %xmm5
	vaddsd %xmm5, %xmm3, %xmm3
	vmovsd %xmm3, (%r9)
	addq $8, %r9
	addq $8, %r11
	decq %rcx
	jnz .Lk_scalarloop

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
