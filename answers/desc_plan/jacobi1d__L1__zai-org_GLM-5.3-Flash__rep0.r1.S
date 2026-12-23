# jacobi1d(long tsteps, long n, double *A, double *B)
# tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx (System V x86-64)
# Repeats tsteps times:
#   B[i] = (A[i-1]+A[i]+A[i+1])/3 for i = 1..n-2
#   A[i] = (B[i-1]+B[i]+B[i+1])/3 for i = 1..n-2
# GNU as, AT&T syntax. Uses AVX for the vector part, SSE2 scalar for the tail.

	.text
	.globl jacobi1d
	.type  jacobi1d, @function
jacobi1d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rbx = outer (timestep) countdown
	movq	%rdi, %rbx

	# r12 = A base, r13 = B base (canonical, preserved across outer loop)
	movq	%rdx, %r12
	movq	%rcx, %r13

	# r14 = core = n - 2 (number of interior elements)
	leaq	-2(%rsi), %r14

	# r15 = vec_bound (bytes) = (core*8) rounded down to multiple of 32
	movq	%r14, %r15
	shlq	$3, %r15
	andq	$-32, %r15

	# Build constant 3.0 without any memory reference:
	# xmm5 = scalar 3.0, ymm4 = broadcast 3.0 x4
	movabsq	$0x4008000000000000, %rax
	vmovq	%rax, %xmm5
	vbroadcastsd %xmm5, %ymm4

.Louter:
	# ---------------- Pass 1: A -> B (vector, 4 doubles per iter) --------
	movq	%r12, %rdx              # src: A[i-1..]
	movq	%r12, %r8
	movq	%r12, %r9
	addq	$8, %r8                 # src: A[i..]
	addq	$16, %r9                # src: A[i+1..]
	movq	%r13, %r10
	addq	$8, %r10                # dst: B[i..]
	movq	%r10, %r11
	addq	%r15, %r11              # end pointer for stores
.Lvec1:
	cmpq	%r11, %r10
	jae	.Ltail1
	vmovupd	(%rdx), %ymm0
	vmovupd	(%r8), %ymm1
	vmovupd	(%r9), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)
	addq	$32, %rdx
	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %r10
	jmp	.Lvec1

	# ---------------- Pass 1 scalar tail (0..3 elements) -----------------
.Ltail1:
	movq	%r15, %r11
	shrq	$3, %r11
	movq	%r14, %rax
	subq	%r11, %rax              # tail element count
	movq	%r12, %rdx              # src running pointer, at element i-1
	movq	%r13, %r10              # dst running pointer, at element i
	leaq	(%rdx,%r15), %rdx       # src = A + vec_bound  -> A[i-1]
	leaq	8(%r10,%r15), %r10      # dst = B + 8 + vec_bound -> B[i]
.Lst1:
	testq	%rax, %rax
	jz	.Lpass2
	movsd	(%rdx), %xmm0           # A[i-1]
	addsd	8(%rdx), %xmm0          # + A[i]
	addsd	16(%rdx), %xmm0         # + A[i+1]
	divsd	%xmm5, %xmm0
	movsd	%xmm0, (%r10)
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rax
	jnz	.Lst1

	# ---------------- Pass 2: B -> A (vector) ----------------------------
.Lpass2:
	movq	%r13, %rdx              # src: B[i-1..]
	movq	%r13, %r8
	movq	%r13, %r9
	addq	$8, %r8                 # src: B[i..]
	addq	$16, %r9                # src: B[i+1..]
	movq	%r12, %r10
	addq	$8, %r10                # dst: A[i..]
	movq	%r10, %r11
	addq	%r15, %r11              # end pointer for stores
.Lvec2:
	cmpq	%r11, %r10
	jae	.Ltail2
	vmovupd	(%rdx), %ymm0
	vmovupd	(%r8), %ymm1
	vmovupd	(%r9), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)
	addq	$32, %rdx
	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %r10
	jmp	.Lvec2

	# ---------------- Pass 2 scalar tail (0..3 elements) -----------------
.Ltail2:
	movq	%r15, %r11
	shrq	$3, %r11
	movq	%r14, %rax
	subq	%r11, %rax              # tail element count
	movq	%r13, %rdx              # src running pointer, at element i-1
	movq	%r12, %r10              # dst running pointer, at element i
	leaq	(%rdx,%r15), %rdx       # src = B + vec_bound  -> B[i-1]
	leaq	8(%r10,%r15), %r10      # dst = A + 8 + vec_bound -> A[i]
.Lst2:
	testq	%rax, %rax
	jz	.Lnext
	movsd	(%rdx), %xmm0           # B[i-1]
	addsd	8(%rdx), %xmm0          # + B[i]
	addsd	16(%rdx), %xmm0         # + B[i+1]
	divsd	%xmm5, %xmm0
	movsd	%xmm0, (%r10)
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rax
	jnz	.Lst2

.Lnext:
	decq	%rbx
	jnz	.Louter

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi1d, .-jacobi1d
	.section	.note.GNU-stack,"",@progbits
