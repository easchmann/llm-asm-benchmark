	.text
	.globl jacobi2d
	.type jacobi2d, @function
	.p2align 4

jacobi2d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	movq %rdi, %r15   # tsteps
	movq %rsi, %r14   # n
	movq %rdx, %r12   # A
	movq %rcx, %r13   # B

	# Load 0.2 into xmm0
	movabs $0x3FC999999999999A, %rax
	subq $16, %rsp
	movq %rax, (%rsp)
	movsd (%rsp), %xmm0
	addq $16, %rsp

	# Precompute n*8 (byte offset per row)
	movq %r14, %rax
	salq %rax, 3          # rax = n * 8, but we'll store in a register
	movq %rax, %r10       # r10 = n * 8 (using r10 which is callee-saved? No, r10-r11 are caller-saved. Let me use a different approach.)
	
	# Actually r10 and r11 are caller-saved in SysV. Let me use rbp-relative or just recompute.
	# Better: store n*8 in a local variable or just recompute when needed.
	# Let's keep n in r14 and compute n*8 as needed, or store it.
	# I'll use %r10 for n*8 since it's a scratch reg we can use (caller-saved but we've saved our own).
	# Actually, to be safe, let me just compute it inline.

.Louter:
	cmpq $0, %r15
	jle .Lfinished

	# n-1 for loop bounds
	movq %r14, %rax
	decq %rax             # rax = n - 1

	# i loop
	movq $1, %rbx
.Li:
	cmpq %rax, %rbx
	jge .Li_end

	# j loop
	movq $1, %r12
.Lj:
	cmpq %rax, %r12
	jge .Lj_end

	# Compute B[i][j] from A
	# base = A + i*n (in bytes: A + i*n*8)
	movq %rbx, %rax
	imulq %r14, %rax      # rax = i * n
	movq %r12, %rcx
	# A[i][j] = *(A + rax*8 + rcx*8) = *(A + (i*n + j)*8)
	salq %rax, 3
	movq %rcx, %rdx
	salq %rdx, 3
	addq %rdx, %rax       # rax = (i*n + j) * 8
	addq %r14, %rax       # wait no, we need to add A pointer
	# Let me redo: offset_bytes = (i*n + j) * 8
	# We have rax = i*n (count), then *8, then add j*8
	# Actually above: rax = i*n (from imul), then salq rax,3 gives i*n*8
	# Then we need to add j*8. But I overwrote rax.
	
	# Let me be very explicit.
	# Step 1: idx = i*n + j
	movq %rbx, %rax       # rax = i
	imulq %r14, %rax      # rax = i*n
	addq %r12, %rax       # rax = i*n + j  (j is in r12)
	salq %rax, 3          # rax = (i*n + j) * 8

	# A[i][j] = *(A + rax)
	movq %r12, %rcx
	addq %rax, %rcx       # rcx = &A[i][j]

	# Load 5 values
	movsd 0(%rcx), %xmm1       # A[i][j]
	movsd -8(%rcx), %xmm2      # A[i][j-1]
	movsd 8(%rcx), %xmm3       # A[i][j+1]

	# n*8 bytes = stride
	movq %r14, %rax
	salq %rax, 3          # rax = n * 8

	# A[i+1][j] = *(A[i][j] + n*8)
	movsd %rax(%rcx), %xmm4     # A[i+1][j]
	# A[i-1][j] = *(A[i][j] - n*8)
	movsd -%rax(%rcx), %xmm5    # A[i-1][j]

	# Sum = A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1

	# B[i][j] = 0.2 * sum
	mulsd %xmm0, %xmm1

	# Store to B[i][j]
	movq %r13, %rcx       # B
	addq %rax, %rcx       # wait, rax was overwritten. Need to recompute offset.
	# Recompute offset
	movq %rbx, %rax
	imulq %r14, %rax
	addq %r12, %rax
	salq %rax, 3
	addq %rcx, %rax       # rax = &B[i][j]
	movsd %xmm1, 0(%rax)

	# Now compute A[i][j] from B
	# Same 5-point stencil on B
	# A_new[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
	
	# Recompute &B[i][j]
	movq %rbx, %rax
	imulq %r14, %rax
	addq %r12, %rax
	salq %rax, 3
	movq %r13, %rcx
	addq %rax, %rcx       # rcx = &B[i][j]

	movsd 0(%rcx), %xmm1       # B[i][j]
	movsd -8(%rcx), %xmm2      # B[i][j-1]
	movsd 8(%rcx), %xmm3       # B[i][j+1]

	# n*8
	movq %r14, %rax
	salq %rax, 3
	movsd %rax(%rcx), %xmm4     # B[i+1][j]
	movsd -%rax(%rcx), %xmm5    # B[i-1][j]

	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	addsd %xmm5, %xmm1

	mulsd %xmm0, %xmm1

	# Store to A[i][j]
	movq %rbx, %rax
	imulq %r14, %rax
	addq %r12, %rax
	salq %rax, 3
	movq %r12, %rcx
	addq %rax, %rcx       # rcx = &A[i][j]
	movsd %xmm1, 0(%rcx)

	incq %r12
	jmp .Lj

.Lj_end:
	incq %rbx
	jmp .Li

.Li_end:
	decq %r15
	jmp .Louter

.Lfinished:
	xorq %eax, %eax
	leave
	ret

	.size jacobi2d, .-jacobi2d
