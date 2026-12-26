	.file	"jacobi2d.S"
	.globl	jacobi2d
	.text
	.p2align 4
	.type	jacobi2d,@function

	# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi2d:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	lea	rbp, [rsp-16]
	and	rsp, -16

	mov	r12, rdi           # r12 = tsteps
	mov	r13, rsi           # r13 = n
	mov	r14, rdx           # r14 = A
	mov	r15, rcx           # r15 = B

	# tsteps loop
	mov	rax, r12
	jmp	.Ltcheck
.Ltloop:
	dec	rax

	# --- Step 1: B[i,j] = 0.2*(A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j]) ---
	mov	r8, 1              # i = 1
	mov	rcx, r13
	sub	rcx, 1             # rcx = n-1, loop while i < n-1, i.e., i <= n-2
	jmp	.Lb_i_check
.Lb_i:
	# For row i, compute B[i,1..n-2]
	mov	r9, 1              # j = 1
	mov	r10, r13
	sub	r10, 2             # r10 = n-2
	jmp	.Lb_j_check
.Lb_j:
	# Compute B[i,j]
	# idx = i*n + j
	mov	r11, r8
	imul	r11, r13
	add	r11, r9            # r11 = i*n + j

	# Load and sum
	movsd	xmm0, [r14 + r11*8]          # A[i,j]
	movsd	xmm1, [r14 + (r11-1)*8]      # A[i,j-1]
	addsd	xmm0, xmm1
	movsd	xmm1, [r14 + (r11+1)*8]      # A[i,j+1]
	addsd	xmm0, xmm1
	movsd	xmm1, [r14 + (r11+r13)*8]    # A[i+1,j]
	addsd	xmm0, xmm1
	movsd	xmm1, [r14 + (r11-r13)*8]    # A[i-1,j]
	addsd	xmm0, xmm1

	# Multiply by 0.2
	movsd	xmm1, [rip + .Ldouble_0_2]
	mulsd	xmm0, xmm1

	# Store to B[i,j]
	movsd	[r15 + r11*8], xmm0

	inc	r9
.Lb_j_check:
	cmp	r9, r10
	jle	.Lb_j

	inc	r8
.Lb_i_check:
	cmp	r8, rcx
	jl	.Lb_i

	# --- Step 2: A[i,j] = 0.2*(B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j]) ---
	mov	r8, 1              # i = 1
	jmp	.La_i_check
.La_i:
	# For row i, compute A[i,1..n-2]
	mov	r9, 1              # j = 1
	mov	r10, r13
	sub	r10, 2             # r10 = n-2
	jmp	.La_j_check
.La_j:
	# Compute A[i,j] from B
	mov	r11, r8
	imul	r11, r13
	add	r11, r9            # r11 = i*n + j

	# Load and sum from B
	movsd	xmm0, [r15 + r11*8]          # B[i,j]
	movsd	xmm1, [r15 + (r11-1)*8]      # B[i,j-1]
	addsd	xmm0, xmm1
	movsd	xmm1, [r15 + (r11+1)*8]      # B[i,j+1]
	addsd	xmm0, xmm1
	movsd	xmm1, [r15 + (r11+r13)*8]    # B[i+1,j]
	addsd	xmm0, xmm1
	movsd	xmm1, [r15 + (r11-r13)*8]    # B[i-1,j]
	addsd	xmm0, xmm1

	# Multiply by 0.2
	movsd	xmm1, [rip + .Ldouble_0_2]
	mulsd	xmm0, xmm1

	# Store to A[i,j]
	movsd	[r14 + r11*8], xmm0

	inc	r9
.La_j_check:
	cmp	r9, r10
	jle	.La_j

	inc	r8
.La_i_check:
	cmp	r8, rcx
	jl	.La_i

.Ltcheck:
	cmp	rax, 0
	jg	.Ltloop

	.section .rodata
.Ldouble_0_2:
	.double	0.2
	.section .text

	# Epilogue
	mov	rsp, rbp
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.size	jacobi2d, .-jacobi2d
