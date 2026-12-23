# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# tsteps timesteps of the 5-point Jacobi stencil over two n x n row-major
# matrices (element (i,j) at index i*n+j):
#
#   each timestep:
#     B[i][j] = 0.2*(A[i][j-1]+A[i][j]+A[i][j+1]+A[i-1][j]+A[i+1][j])
#     then  A[i][j] = 0.2*(B[i][j-1]+B[i][j]+B[i][j+1]+B[i-1][j]+B[i+1][j])
#   for all interior indices 1 <= i,j <= n-2.
#
# The border rows/columns of both A and B are read but never written, so
# they keep their initial values as fixed boundaries. A and B do not overlap.
#
# GNU assembler, AT&T syntax, System V ABI, Linux x86-64.
# Uses AVX (256-bit) instructions only - no AVX-512. No function calls.
#
# Register usage:
#   rbp  = timestep counter (counts down)
#   rbx  = A base pointer (never modified)
#   r12  = B base pointer (never modified)
#   r13  = source row pointer      (pass 1: rows of A; pass 2: rows of B)
#   r14  = destination row pointer (pass 1: rows of B; pass 2: rows of A)
#   r15  = S = 8*n, row stride in bytes
#   r11  = -S  (so up-neighbour = (%rax,%r11))
#   r10  = pass flag (0 = A->B pass, nonzero = B->A pass)
#   rcx  = row counter (n-2), preserved untouched through the row body
#   rax  = walking pointer into source row
#   r8   = walking pointer into destination row
#   r9   = m = n-2 interior columns of a row
#   rdx  = chunk/pair/tail counters (recomputed as needed)
#   ymm0 = broadcast 0.2 constant (loaded once, no calls are made)
#   ymm1..ymm3 / xmm1..xmm2 = scratch vectors

	.section	.rodata
	.align	32
.Lc_02:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbp		# rbp = tsteps
	movq	%rsi, %r15
	shlq	$3, %r15		# r15 = S = 8*n
	movq	%r15, %r11
	negq	%r11			# r11 = -S
	movq	%rdx, %rbx		# rbx = A
	movq	%rcx, %r12		# r12 = B
	vbroadcastsd	.Lc_02(%rip), %ymm0

.Ltimestep:
	# ---------- pass 1: read A, write B ----------
	movq	%rbx, %r13
	movq	%r12, %r14
	xorl	%r10d, %r10d		# pass flag 0
	jmp	.Lpstart

.Lp2:
	# ---------- pass 2: read B, write A ----------
	movq	%r12, %r13
	movq	%rbx, %r14
	movl	$1, %r10d		# pass flag 1

.Lpstart:
	addq	%r15, %r13		# src row 1  (base + S)
	addq	%r15, %r14		# dst row 1
	movq	%r15, %rcx
	shrq	$3, %rcx
	subq	$2, %rcx		# rows to process = n - 2
	jz	.Lpdone

.Lrow:
	# ---- process one row: r13 src, r14 dst, r15 = S ----
	leaq	8(%r13), %rax		# first interior element (col 1)
	leaq	8(%r14), %r8
	movq	%r15, %r9
	shrq	$3, %r9
	subq	$2, %r9			# r9 = m = n - 2 interior columns

	movq	%r9, %rdx
	shrq	$2, %rdx		# rdx = number of 4-element chunks
	testq	$1, %rdx		# odd chunk count?
	jz	.Lpairs

	# one leftover 4-wide chunk (executes at most once here)
	vmovupd	-8(%rax), %ymm1			# left
	vmovupd	(%rax), %ymm2			# center
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	8(%rax), %ymm2			# right
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rax,%r11), %ymm2		# up   (rax - S)
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rax,%r15), %ymm2		# down (rax + S)
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8)
	addq	$32, %rax
	addq	$32, %r8

.Lpairs:
	shrq	$1, %rdx		# rdx = pairs of chunks
	jz	.Ltail
.Lvpair:
	# chunk 1
	vmovupd	-8(%rax), %ymm1			# left
	vmovupd	(%rax), %ymm2			# center
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	8(%rax), %ymm2			# right
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rax,%r11), %ymm2		# up
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%rax,%r15), %ymm2		# down
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8)
	# chunk 2
	vmovupd	24(%rax), %ymm1
	vmovupd	32(%rax), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	40(%rax), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	32(%rax,%r11), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	32(%rax,%r15), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r8)
	addq	$64, %rax
	addq	$64, %r8
	decq	%rdx
	jnz	.Lvpair

.Ltail:
	# scalar tail: m & 3 elements, rax/r8 already past vector part
	movq	%r9, %rdx
	andq	$3, %rdx
	jz	.Lrowend
.Lscalar:
	vmovsd	-8(%rax), %xmm1		# left
	vmovsd	(%rax), %xmm2		# center
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	8(%rax), %xmm2		# right
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rax,%r11), %xmm2	# up
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rax,%r15), %xmm2	# down
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8)
	addq	$8, %rax
	addq	$8, %r8
	decq	%rdx
	jnz	.Lscalar

.Lrowend:
	addq	%r15, %r13
	addq	%r15, %r14
	decq	%rcx
	jnz	.Lrow

.Lpdone:
	testl	%r10d, %r10d
	jz	.Lp2			# pass A->B done, run pass B->A
	decq	%rbp			# both passes of this timestep done
	jnz	.Ltimestep

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.Lfend:
	.size	jacobi2d, .Lfend - jacobi2d
