	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	movq %rdi, %r15       # m
	movq %rsi, %r14       # n
	movq %rcx, %r12       # A
	movq %r8,  %r13       # B

	# alpha: edx contains the lower 32 bits of the double (alpha passed in xmm0? No, System V: first 6 args in regs.
	# double alpha is 3rd arg. In System V AMD64, doubles are passed in SSE registers.
	# Wait, the problem says:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# m -> rdi
	# n -> rsi
	# alpha -> xmm0 (or xmm1?)
	# A -> rdx
	# B -> rcx
	# 
	# Let's re-verify System V AMD64 calling convention.
	# 1. rdi (m)
	# 2. rsi (n)
	# 3. xmm0 (alpha)
	# 4. rdx (A)
	# 5. rcx (B)
	# 
	# The previous code assumed:
	# %rdi: m
	# %rsi: n
	# %edx: alpha  <-- WRONG. alpha is in xmm0.
	# %rcx: A     <-- WRONG. A is in rdx.
	# %r8: B      <-- WRONG. B is in rcx.
	
	# Correct argument registers:
	# rdi: m
	# rsi: n
	# xmm0: alpha
	# rdx: A
	# rcx: B

	# Reload correct values into callee-saved or working registers.
	movq %rdi, %r15       # m
	movq %rsi, %r14       # n
	movq %rdx, %r12       # A
	movq %rcx, %r13       # B
	vmovapd %xmm0, %xmm1  # Save alpha? Or just use xmm0. But we need to preserve it for scaling.
	# Let's broadcast alpha to ymm0 for vector use.
	vbroadcastsd %xmm0, %ymm0 

	# Precompute strides in bytes
	movq %r15, %r11       # temp
	shlq $3, %r11         # stride_A = m * 8
	movq %r14, %r10       # temp
	shlq $3, %r10         # stride_B = n * 8

	# Outer loop counter i
	movq $0, %rax

.Louter:
	cmpq %r15, %rax
	jae .Ldone

	# i = %rax
	# k_count = m - i - 1
	movq %r15, %rcx
	subq %rax, %rcx
	decq %rcx             # %rcx = number of k iterations (from m-1 down to i+1)

	# Pointer to B[i] (row i start)
	movq %rax, %rdx
	imulq %r14, %rdx      # rdx = i * n
	leaq (%r13, %rdx, 8), %r11  # %r11 = B + i * n * 8 = &B[i][0]
	
	# Pointer to A[m-1][i]
	# addr = A + ((m-1)*m + i) * 8
	# = A + ((m-1)*8*m + i*8)
	# Let's compute offset: ((m-1)*m + i) * 8
	movq %r15, %rdx
	decq %rdx             # m-1
	imulq %r15, %rdx      # (m-1)*m
	addq %rax, %rdx       # (m-1)*m + i
	leaq (%r12, %rdx, 8), %r12  # Wait, r12 is A base. Let's use a temp.
	# Actually, let's keep A base in r12.
	# Let %r14 be current A pointer? No, r14 is n.
	# Let's use %r9 for current A pointer, %r8 for current B pointer in k-loop.
	
	# Recompute A pointer for start of k-loop (k = m-1)
	movq %r15, %rdx
	decq %rdx
	imulq %r15, %rdx
	addq %rax, %rdx
	shlq $3, %rdx
	leaq (%r12, %rdx), %r9  # %r9 = &A[m-1][i]

	# j loop: process columns
	movq %r14, %rdx       # %rdx = n (remaining columns)
	movq $0, %r8          # %r8 = current column offset (in elements)

	# Vector part: while n >= 8
.Ljvec:
	cmpq $8, %rdx
	jl .Ljscal

	# Current B[i][j] pointer
	# %r11 is &B[i][0]. Offset by r8 (elements) -> r8 * 8 bytes.
	leaq (%r11, %r8, 8), %r10  # %r10 = &B[i][j]

	# Initialize accumulator
	vpxor %ymm1, %ymm1, %ymm1

	# Current A pointer is %r9
	# Current B[k][j] pointer for k=m-1
	# addr = B + ((m-1)*n + j) * 8
	# j = r8
	movq %r15, %r16
	decq %r16             # m-1
	imulq %r14, %r16      # (m-1)*n
	addq %r8, %r16        # (m-1)*n + j
	shlq $3, %r16
	leaq (%r13, %r16), %r17  # %r17 = &B[m-1][j]

	# k loop
	movq %rcx, %r16       # k count
.Lkloop:
	testq %r16, %r16
	je .Lkend

	# Load A[k][i]
	vmovsd (%r9), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# Load B[k][j..j+7]
	vmovupd (%r17), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm3, %ymm1, %ymm1

	# Move to next k (decrement)
	subq %r11, %r9        # A stride
	subq %r10, %r17       # B stride
	decq %r16
	jmp .Lkloop

.Lkend:
	# Update B[i][j..j+7]
	vmovupd (%r10), %ymm3
	vaddpd %ymm1, %ymm3, %ymm3
	vmulpd %ymm0, %ymm3, %ymm3
	vmovupd %ymm3, (%r10)

	# Next j chunk
	addq $8, %r8
	subq $8, %rdx
	jmp .Ljvec

.Ljscal:
	# Scalar tail
	# %rdx = remaining columns (0 to 7)
	jne .Ljsbody
	jmp .Lnexti

.Ljsbody:
	# Process one column j = r8
	leaq (%r11, %r8, 8), %r10  # &B[i][j]
	
	# Reset A and B pointers for k-loop
	# A pointer: %r9
	movq %r15, %rdx
	decq %rdx
	imulq %r15, %rdx
	addq %rax, %rdx
	shlq $3, %rdx
	leaq (%r12, %rdx), %r9

	# B pointer: &B[m-1][j]
	movq %r15, %rdx
	decq %rdx
	imulq %r14, %rdx
	addq %r8, %rdx
	shlq $3, %rdx
	leaq (%r13, %rdx), %r17

	# Accumulator scalar
	vxorpd %xmm1, %xmm1, %xmm1

	movq %rcx, %r16
.Lksloop:
	testq %r16, %r16
	je .Lksend

	vmovsd (%r9), %xmm2
	vmovupd (%r17), %xmm3
	vmulsd %xmm2, %xmm3, %xmm3
	vaddsd %xmm3, %xmm1, %xmm1

	subq %r11, %r9
	subq %r10, %r17
	decq %r16
	jmp .Lksloop

.Lksend:
	vmovsd (%r10), %xmm3
	vaddsd %xmm1, %xmm3, %xmm3
	vmulsd %xmm0, %xmm3, %xmm3
	vmovsd %xmm3, (%r10)

	addq $1, %r8
	decq %rdx
	cmpq $0, %rdx
	jne .Ljsbody

.Lnexti:
	incl %rax
	jmp .Louter

.Ldone:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbp
	ret

	.size trmm, .-trmm
