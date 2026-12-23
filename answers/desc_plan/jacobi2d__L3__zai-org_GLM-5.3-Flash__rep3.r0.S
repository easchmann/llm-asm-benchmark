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
#   rbx  = A base pointer
#   r12  = B base pointer
#   rbp  = timestep counter (counts down)
#   r13  = source row pointer  (pass 1: A; pass 2: B)
#   r14  = destination row pointer (pass 1: B; pass 2: A)
#   r15  = S = 8*n, row stride in bytes (also -S for up/down offsets)
#   r9   = source walking pointer; r10 = destination walking pointer
#   rcx  = vector chunk counter; rdx = scalar tail counter
#   rsi  = scalar tail walking pointer
#   ymm0 = broadcast 0.2 constant (survives the whole function; no calls)
#   ymm1..ymm4 = scratch vectors; ymm5 = per-chunk accumulator

	.section	.rodata
	.align	32
.Lc_02:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx

	movq	%rdi, %rbp		# rbp = tsteps
	movq	%rsi, %r15
	shlq	$3, %r15		# r15 = S = 8*n
	movq	%rdx, %rbx		# rbx = A
	movq	%rcx, %r12		# r12 = B
	vbroadcastsd	.Lc_02(%rip), %ymm0

.Ltimestep:
	# ---- set up pass 1: read A, write B ----
	# src base in r13, dst base in r14; alternate between passes
	movq	%rbx, %r13
	movq	%r12, %r14
	leaq	.Lpass_loop(%rip), %r8
	jmp	.Lrun_pass

.Lpass_b:
	movq	%r12, %r13		# pass 2: read B, write A
	movq	%rbx, %r14
	leaq	.Lpass_loop(%rip), %r8
	jmp	.Lrun_pass

.Lrun_pass:
	movq	%r13, %rax
	addq	%r15, %rax		# r13 = src base + S (row 1)
	movq	%rax, %r13
	movq	%r14, %rax
	addq	%r15, %rax		# r14 = dst base + S (row 1)
	movq	%rax, %r14

	movq	%r15, %rcx
	shrq	$3, %rcx
	subq	$2, %rcx		# rcx = rows to process = n-2
	je	.Lpass_done
	jmp	*%r8

.Lpass_loop:
	# ===================== process one row =====================
	# r13: source row start, r14: destination row start, r15 = S
	movq	%r15, %rdx
	shrq	$3, %rdx
	subq	$2, %rdx		# rdx = m = interior columns = n-2
	leaq	8(%r13), %r9		# r9 = src + 8  (first element)
	leaq	8(%r14), %r10		# r10 = dst + 8

	# vector part: r9v = rdx >> 2 full 4-element chunks
	movq	%rdx, %rcx
	shrq	$2, %rcx		# rcx = number of vector chunks
	je	.Ltail_j

	movq	%r9, %rax
	movq	%r10, %rsi
.Lvrow:
	vmovupd	-8(%rax), %ymm1		# left
	vmovupd	 8(%rax), %ymm2		# right
	vmovupd	(%rax,%r15), %ymm3	# down
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%rax), %ymm2		# center
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	-8(%rax,%r15), %ymm2	# up
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rax
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lvrow

	# scalar tail: rdx & 3 elements (0..3), walking pointers r9/rsi
	movq	%rdx, %rcx
	andq	$3, %rcx
	je	.Lnext_row
	movq	%r9, %rax
	movq	%r10, %rsi
.Ltail:
	vmovsd	-8(%rax), %xmm1		# left
	vmovsd	 8(%rax), %xmm2		# right
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rax,%r15), %xmm2	# down
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	-8(%rax,%r15), %xmm2	# up
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%rax), %xmm2		# center
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rax
	addq	$8, %rsi
	decq	%rcx
	jnz	.Ltail
.Ltail_j:
	jmp	.Lnext_row

.Lnext_row:
	addq	%r15, %r13
	addq	%r15, %r14
	# decrement row counter (kept live in the row-loop register below)
	jmp	.Lrowdec

.Lrowdec:
	movq	%r15, %rcx		# BAR: overwrites chunk counter
	subq	$1, %rcx
	jnz	.Lpass_loop
	jmp	.Lpass_done

.Lpass_done:
	# decide: after pass 1 (read A) run pass 2, after pass 2 end timestep
	cmpq	%r12, %r13
	je	.Lwas_b			# last pass had src == B?  (BAR path)
	jmp	.Lpass_b

.Lrunningpassb:

.Lwas_b:
.Lrunningpassb_label:
	decq	%rbp
	jnz	.Ltimestep
.Lfinish:
	vzeroupper
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
.Lfend:
	.size	jacobi2d, .Lfend - jacobi2d
