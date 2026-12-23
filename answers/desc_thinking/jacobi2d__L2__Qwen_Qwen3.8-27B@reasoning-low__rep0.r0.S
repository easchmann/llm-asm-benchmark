	.globl jacobi2d
	.type jacobi2d, @function

	.section .rodata
	.align 8
.Lc_02:
	.double 0.2

	.text
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments to callee-saved registers
	movq	%rdx, %r12		# r12 = A base
	movq	%rcx, %r13		# r13 = B base
	movq	%rsi, %r14		# r14 = n
	movq	%rsi, %r15		# r15 = n
	salq	$3, %r15		# r15 = n*8 (row stride in bytes)
	# rdi = tsteps (outer loop counter)

	# Load constant 0.2 into all 4 YMM lanes
	vbroadcastsd	.Lc_02(%rip), %ymm0

	cmpq	$1, %rdi
	jl	.Ldone

.Louter:
	# === PASS 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) ===
	movq	%r12, %r8			# r8  = A row 0  (i-1 when i=1)
	leaq	(%r12,%r15), %r9		# r9  = A row 1  (i when i=1)
	leaq	(%r12,%r15,2), %r10	# r10 = A row 2  (i+1 when i=1)
	leaq	(%r13,%r15), %r11		# r11 = B row 1  (dst row i=1)
	movq	%r14, %rcx
	subq	$2, %rcx			# rcx = n-2 (number of interior rows)
	movq	$1, %rsi			# pass flag = 1
	jmp	.Lstencil

.Lpass1_end:
	# === PASS 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) ===
	movq	%r13, %r8			# r8  = B row 0
	leaq	(%r13,%r15), %r9		# r9  = B row 1
	leaq	(%r13,%r15,2), %r10	# r10 = B row 2
	leaq	(%r12,%r15), %r11		# r11 = A row 1
	movq	%r14, %rcx
	subq	$2, %rcx			# rcx = n-2
	movq	$2, %rsi			# pass flag = 2
	# fall through to .Lstencil

.Lstencil:
	# Shared stencil computation for all n-2 interior rows.
	# r8 = src row (i-1), r9 = src row i, r10 = src row (i+1), r11 = dst row i
	# rcx = row counter (n-2 iterations)
.Lrow_loop:
	movq	%r14, %rax
	subq	$2, %rax			# rax = n-2 (number of interior columns)
	movq	$8, %rdx			# rdx = byte offset of column 1

	# --- Vectorized inner loop: process 4 columns at a time ---
.Lvec_loop:
	cmpq	$4, %rax
	jb	.Lscalar_loop

	# Load the 5 stencil rows (each 4 doubles = 32 bytes)
	vmovupd	(%r8,%rdx), %ymm1		# src[i-1][j..j+3]
	vmovupd	(%r9,%rdx,-8), %ymm2	# src[i][j-1..j+2]
	vmovupd	(%r9,%rdx), %ymm3		# src[i][j..j+3]
	vmovupd	(%r9,%rdx,8), %ymm4		# src[i][j+1..j+4]
	vmovupd	(%r10,%rdx), %ymm5		# src[i+1][j..j+3]

	# Accumulate: sum all 5, then multiply by 0.2
	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1

	# Store result
	vmovupd	%ymm1, (%r11,%rdx)

	addq	$32, %rdx			# advance 4 columns (4*8 bytes)
	subq	$4, %rax
	jmp	.Lvec_loop

	# --- Scalar inner loop: handle remaining 1-3 columns ---
.Lscalar_loop:
	cmpq	$0, %rax
	jle	.Lrow_done

.Lscalar_body:
	movsd	(%r8,%rdx), %xmm1		# src[i-1][j]
	movsd	(%r9,%rdx,-8), %xmm2	# src[i][j-1]
	movsd	(%r9,%rdx), %xmm3		# src[i][j]
	movsd	(%r9,%rdx,8), %xmm4		# src[i][j+1]
	movsd	(%r10,%rdx), %xmm5		# src[i+1][j]

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1
	mulsd	%xmm0, %xmm1

	movsd	%xmm1, (%r11,%rdx)

	addq	$8, %rdx
	decq	%rax
	jg	.Lscalar_body

.Lrow_done:
	# Advance all row pointers to next row
	addq	%r15, %r8
	addq	%r15, %r9
	addq	%r15, %r10
	addq	%r15, %r11
	decq	%rcx
	jg	.Lrow_loop

	# Stencil pass complete; branch based on pass flag
	cmpq	$1, %rsi
	je	.Lpass1_end

	# Both passes done; decrement timestep counter
	decq	%rdi
	jg	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size jacobi2d, .-jacobi2d
