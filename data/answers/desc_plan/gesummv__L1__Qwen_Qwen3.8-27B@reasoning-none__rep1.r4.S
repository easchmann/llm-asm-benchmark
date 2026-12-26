	.section .text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# System V AMD64 ABI
	# Integer/pointer args: %rdi=n, %rsi=A, %rdx=B, %rcx=tmp, %r8=x, %r9=y
	# Floating point args: %xmm0=alpha, %xmm1=beta

	# Save callee-saved registers
	pushq %rbx
	pushq %r11
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load arguments into callee-saved registers
	movq %rdi, %r12        # r12 = n
	movq %rsi, %r13        # r13 = A
	movq %rdx, %r14        # r14 = B
	movq %rcx, %r15        # r15 = tmp
	movq %r8,  %rbx        # rbx = x
	movq %r9,  %r11        # r11 = y

	# Outer loop: i from 0 to n-1
	movq $0, %r9           # r9 = i (row counter)

.Louter:
	cmpq %r12, %r9
	je .Ldone

	# Compute row offset = i * n * 8 bytes
	movq %r9, %rax
	mulq %r12
	shlq $3, %rax          # rax = i * n * 8

	# Set up pointers for this row
	leaq (%r13,%rax), %r10  # r10 = pA (start of row i in A)
	leaq (%r14,%rax), %r8   # r8  = pB (start of row i in B)
	leaq (%r15,%r9,8), %rcx # rcx = pT (tmp + i*8)
	leaq (%r11,%r9,8), %rdx # rdx = pY (y + i*8)

	# Initialize accumulators (256-bit)
	vxorpd %ymm2, %ymm2, %ymm2     # acc_A = 0
	vxorpd %ymm3, %ymm3, %ymm3     # acc_B = 0

	# pX points to x (same for all rows)
	movq %rbx, %rax           # rax = pX (current)

	# Number of vector iterations: n / 4
	movq %r12, %rax
	shrq $2, %rax             # rax = n / 4 (temporary use, will reload pX)

	# If vec_count > 0, do vector loop
	testq %rax, %rax
	jz .Lscalar_start

.Lvector_loop:
	vmovupd (%r10), %ymm4    # load 4 doubles from A row
	vmovupd (%r8), %ymm5     # load 4 doubles from B row
	vmovupd (%rbx,%r12,8), %ymm6  # This is wrong, need pX
	# Need to track pX separately

	# Let me use a different approach
