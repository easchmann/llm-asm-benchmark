	.text
	.globl trmm
	.type trmm, @function

trmm:
	# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	# r12 = n & -4 (number of vector columns)
	movq	%rsi, %r12
	andq	$-4, %r12

	# Compute 8*m and 8*n
	movq	%rdi, %rax
	shlq	$3, %rax		# rax = 8*m
	movq	%rax, %r11		# r11 = 8*m
	movq	%rsi, %rax
	shlq	$3, %rax		# rax = 8*n
	movq	%rax, %r10		# r10 = 8*n

	# Broadcast alpha to ymm0
	vbroadcastsd	%xmm0, %ymm0

	# Outer loop: i from 0 to m-1
	movq	$0, %r9		# r9 = i

.Louter:
	cmpq	%rdi, %r9
	jge	.Ldone

	# r8 = pointer to B row i: B + 8*n*i
	movq	%r10, %rax
	imulq	%r9, %rax		# rax = 8*n*i
	leaq	(%rcx, %rax), %r8

	# Vector part: j from 0 to r12-1, step 4
	movq	$0, %rbx		# rbx = j offset
	cmpq	%r12, %rbx
	je	.Lscalar_part

.Lvec_j:
	# Load B[i][rbx .. rbx+3] into ymm3
	leaq	(%r8, %rbx, 8), %rax
	vmovupd	(%rax), %ymm3

	# For k from i+1 to m-1
	movq	%r9, %r13
	addq	$1, %r13		# r13 = k
	cmpq	%rdi, %r13
	je	.Lscale_vec

.Lk_loop_vec:
	# Compute &A[k*m + i] = A + 8*(k*m + i)
	# 8*k*m = r11 * k  (r11 = 8*m)
	# 8*i  = r9 * 8
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = 8*k*m
	leaq	(%rax, %r9, 8), %rax  # rax = 8*(k*m) + 8*i = 8*(k*m+i)
	leaq	(%rdx, %rax), %rax	# rax = &A[k*m + i]

	# Load A[k][i] and broadcast
	vmovsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Load B[k][rbx .. rbx+3]
	# B row k starts at B + 8*n*k
	movq	%r10, %rax
	imulq	%r13, %rax		# rax = 8*n*k
	leaq	(%rax, %rbx, 8), %rax  # rax = 8*n*k + 8*rbx
	leaq	(%rcx, %rax), %rax	# rax = &B[k][rbx]
	vmovupd	(%rax), %ymm5

	# ymm3 += ymm2 * ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$1, %r13
	cmpq	%rdi, %r13
	jl	.Lk_loop_vec

.Lscale_vec:
	vmulpd	%ymm0, %ymm3, %ymm3
	leaq	(%r8, %rbx, 8), %rax
	vmovupd	%ymm3, (%rax)

	addq	$4, %rbx
	cmpq	%r12, %rbx
	jb	.Lvec_j

.Lscalar_part:
	# Process scalar tail: j from r12 to n-1
	movq	%r12, %rbx
	cmpq	%rsi, %rbx
	je	.Lnext_i

.Lscalar_j:
	# Load B[i][rbx]
	leaq	(%r8, %rbx, 8), %rax
	vmovsd	(%rax), %xmm3

	# For k from i+1 to m-1
	movq	%r9, %r13
	addq	$1, %r13		# r13 = k
	cmpq	%rdi, %r13
	je	.Lscale_scalar

.Lk_loop_scalar:
	# Compute &A[k*m + i]
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = 8*k*m
	leaq	(%rax, %r9, 8), %rax  # rax = 8*(k*m+i)
	leaq	(%rdx, %rax), %rax	# rax = &A[k*m + i]
	vmovsd	(%rax), %xmm2

	# Load B[k][rbx]
	movq	%r10, %rax
	imulq	%r13, %rax		# rax = 8*n*k
	leaq	(%rax, %rbx, 8), %rax  # rax = 8*n*k + 8*rbx
	leaq	(%rcx, %rax), %rax	# rax = &B[k][rbx]
	vmovsd	(%rax), %xmm5

	vmulpd	%xmm2, %xmm5, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3

	addq	$1, %r13
	cmpq	%rdi, %r13
	jl	.Lk_loop_scalar

.Lscale_scalar:
	vmulpd	%xmm0, %xmm3, %xmm3
	leaq	(%r8, %rbx, 8), %rax
	vmovsd	%xmm3, (%rax)

	addq	$1, %rbx
	cmpq	%rsi, %rbx
	jb	.Lscalar_j

.Lnext_i:
	addq	$1, %r9
	cmpq	%rdi, %r9
	jb	.Louter

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
