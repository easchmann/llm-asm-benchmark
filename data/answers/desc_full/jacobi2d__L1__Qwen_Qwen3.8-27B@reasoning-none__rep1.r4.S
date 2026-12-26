	.file	"jacobi2d.S"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
	.align 16

# void jacobi2d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

jacobi2d:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	movq	%rdi, %rbx       # tsteps
	movq	%rsi, %r12       # n
	movq	%rdx, %r13       # A
	movq	%rcx, %r14       # B

	# Load 0.2
	movsd	.Lc02(%rip), %xmm0

	# n*8 for row stride in bytes
	movq	%r12, %r15
	salq	$3, %r15          # r15 = n * 8

.Louter_loop:
	cmpq	$0, %rbx
	jle	.Ldone

	# === Pass 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]) ===
	# for i = 1 to n-2, j = 1 to n-2

	movq	$1, %rax         # i
	movq	%r12, %rcx
	decq	%rcx             # n-1
.Lpass1_row:
	cmpq	%rax, %rcx
	jge	.Lpass1_done

	# row offset for A: i * n * 8
	movq	%r15, %rsi
	imulq	%rax, %rsi      # rsi = i * n * 8

	movq	$1, %rdx        # j
.Lpass1_col:
	cmpq	%rcx, %rdx
	jge	.Lpass1_nextrow

	# base address for A[i][j]
	# = r13 + rsi + rdx*8
	movq	%rdx, %r11
	salq	$3, %r11        # r11 = j * 8
	leaq	(%r13, %rsi), %r10
	addq	%r11, %r10      # r10 = r13 + rsi + r11

	# Load 5 neighbors from A
	movsd	(%r10), %xmm1           # A[i][j]
	subq	$8, %r10
	movsd	(%r10), %xmm2           # A[i][j-1]
	addq	$8, %r10
	movsd	(%r10), %xmm3           # A[i][j+1]
	addq	%r15, %r10
	movsd	(%r10), %xmm4           # A[i+1][j]
	subq	%r15, %r10
	subq	%r15, %r10
	movsd	(%r10), %xmm5           # A[i-1][j]
	# Restore r10 to A[i][j] for store calculation
	addq	%r15, %r10
	addq	%r15, %r10
	subq	$8, %r10
	addq	$8, %r10

	# Sum: A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1

	# Multiply by 0.2
	mulsd	%xmm0, %xmm1

	# Store to B[i][j]
	# B[i][j] is at r14 + rsi + r11
	leaq	(%r14, %rsi), %r9
	addq	%r11, %r9
	movsd	%xmm1, (%r9)

	incq	%rdx
	jmp	.Lpass1_col

.Lpass1_nextrow:
	incq	%rax
	jmp	.Lpass1_row

.Lpass1_done:

	# === Pass 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]) ===
	# for i = 1 to n-2, j = 1 to n-2

	movq	$1, %rax         # i
	movq	%r12, %rcx
	decq	%rcx
.Lpass2_row:
	cmpq	%rax, %rcx
	jge	.Lpass2_done

	# row offset for B: i * n * 8
	movq	%r15, %rsi
	imulq	%rax, %rsi      # rsi = i * n * 8

	movq	$1, %rdx        # j
.Lpass2_col:
	cmpq	%rcx, %rdx
	jge	.Lpass2_nextrow

	# base address for B[i][j]
	movq	%rdx, %r11
	salq	$3, %r11        # r11 = j * 8
	leaq	(%r14, %rsi), %r10
	addq	%r11, %r10      # r10 = r14 + rsi + r11

	# Load 5 neighbors from B
	movsd	(%r10), %xmm1           # B[i][j]
	subq	$8, %r10
	movsd	(%r10), %xmm2           # B[i][j-1]
	addq	$8, %r10
	movsd	(%r10), %xmm3           # B[i][j+1]
	addq	%r15, %r10
	movsd	(%r10), %xmm4           # B[i+1][j]
	subq	%r15, %r10
	subq	%r15, %r10
	movsd	(%r10), %xmm5           # B[i-1][j]
	# Restore r10 to B[i][j]
	addq	%r15, %r10
	addq	%r15, %r10
	subq	$8, %r10
	addq	$8, %r10

	# Sum
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1

	# Multiply by 0.2
	mulsd	%xmm0, %xmm1

	# Store to A[i][j]
	leaq	(%r13, %rsi), %r9
	addq	%r11, %r9
	movsd	%xmm1, (%r9)

	incq	%rdx
	jmp	.Lpass2_col

.Lpass2_nextrow:
	incq	%rax
	jmp	.Lpass2_row

.Lpass2_done:

	decq	%rbx
	jmp	.Louter_loop

.Ldone:
	popl	%rbx
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	ret

	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align 8
.Lc02:
	.quad	0x3fc999999999999a   # 0.2
