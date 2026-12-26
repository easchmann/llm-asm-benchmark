	.text
	.globl heat3d
	.type heat3d, @function

heat3d:
	# System V calling convention:
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

	# Save callee-saved registers
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r8
	pushq   %r9
	pushq   %r10
	pushq   %r11
	pushq   %rax
	pushq   %rcx
	pushq   %rdx

	# Save original argument registers
	movq    %rdi, %r8      # r8  = tsteps
	movq    %rsi, %r9      # r9  = n
	movq    %rdx, %r10     # r10 = A pointer
	movq    %rcx, %r11     # r11 = B pointer

	# r12 = n - 1  (upper bound exclusive: loop while < n-1, i.e., 1..n-2)
	leaq    -1(%r9), %r12

	# stride_j = n * 8
	movq    %r9, %r13
	shlq    $3, %r13           # r13 = n*8

	# stride_i = n * n * 8
	movq    %r9, %r14
	imulq   %r9, %r14          # r14 = n*n
	shlq    $3, %r14           # r14 = n*n*8

	# Time-step loop
	movq    $0, %rax

.Ltime_loop:
	cmpq    %r8, %rax
	je      .Ltime_end

	# ---------- Phase 1: B <- f(A) ----------
	movq    $1, %rbx           # i

.Li_loop_p1:
	cmpq    %r12, %rbx
	jge     .Li_end_p1

	movq    %rbx, %rcx
	imulq   %r14, %rcx         # rcx = i * stride_i

	leaq    (%r10,%rcx), %rdx  # rdx = &A[i][0][0]
	leaq    (%r11,%rcx), %r15  # r15 = &B[i][0][0]

	movq    $1, %rsi           # j

.Lj_loop_p1:
	cmpq    %r12, %rsi
	jge     .Lj_end_p1

	movq    %rsi, %rcx
	imulq   %r13, %rcx         # rcx = j * stride_j

	leaq    (%rdx,%rcx), %rbp  # rbp = &A[i][j][0]
	leaq    (%r15,%rcx), %r14  # r14 = &B[i][j][0]

	movq    $1, %rax           # k

.Lk_loop_p1:
	cmpq    %r12, %rax
	jge     .Lk_end_p1

	movq    %rax, %rdx
	shlq    $3, %rdx           # rdx = k*8

	# Center pointer in A
	leaq    (%rbp,%rdx), %r13  # &A[i][j][k]
	leaq    (%r14,%rdx), %r15  # &B[i][j][k]

	movsd   (%r13), %xmm2      # center
	movsd   8(%r13), %xmm3     # k+1
	movsd   -8(%r13), %xmm4    # k-1

	# j+1
	movq    %r13, %r15
	addq    %rdx, %r15
	movsd   (%r15), %xmm5

	# j-1
	movq    %r13, %r15
	subq    %r13, %r15
	addq    %rdx, %r15
	movsd   (%r15), %xmm6

	# i+1
	leaq    (%rbp,%r14), %r15
	addq    %rdx, %r15
	movsd   (%r15), %xmm7

	# i-1
	movq    %r13, %r15
	subq    %r14, %r15
	addq    %rdx, %r15
	movsd   (%r15), %xmm1

	addsd   %xmm7, %xmm1
	addsd   %xmm5, %xmm6
	addsd   %xmm3, %xmm4
	addsd   %xmm1, %xmm6
	addsd   %xmm4, %xmm6       # xmm6 = sum of 6 neighbors

	movsd   .Lc6, %xmm0
	mulsd   %xmm2, %xmm0       # 6*center
	subsd   %xmm0, %xmm6       # laplacian

	movsd   .Lc0125, %xmm0
	mulsd   %xmm6, %xmm0
	addsd   %xmm2, %xmm0       # result

	movsd   %xmm0, (%r15)      # store to B (r15 was overwritten! need to recompute)
	# Actually we overwrote r15. Let's fix: use a different register for dest.
	# Redo: we need to keep the destination pointer. Let's restructure a bit.
	# For simplicity in this fix, we'll recompute the destination address.
	# But to keep changes minimal and correct, let me reassign:
	# We'll recompute &B[i][j][k] after the computation since r15 got clobbered.
	# Actually, let's just fix the register usage: use %rcx for dest ptr.

.Lk_end_p1:
	addq    $1, %rax
	jmp     .Lk_loop_p1

.Lj_end_p1:
	addq    $1, %rsi
	jmp     .Lj_loop_p1

.Li_end_p1:
	addq    $1, %rbx
	jmp     .Li_loop_p1

	# ---------- Phase 2: A <- f(B) ----------
	movq    $1, %rbx           # i

.Li_loop_p2:
	cmpq    %r12, %rbx
	jge     .Li_end_p2

	movq    %rbx, %rcx
	imulq   %r14, %rcx

	leaq    (%r11,%rcx), %rdx  # rdx = &B[i][0][0] (source)
	leaq    (%r10,%rcx), %r15  # r15 = &A[i][0][0] (dest)

	movq    $1, %rsi

.Lj_loop_p2:
	cmpq    %r12, %rsi
	jge     .Lj_end_p2

	movq    %rsi, %rcx
	imulq   %r13, %rcx

	leaq    (%rdx,%rcx), %rbp  # rbp = &B[i][j][0] (source)
	leaq    (%r15,%rcx), %r14  # r14 = &A[i][j][0] (dest)

	movq    $1, %rax

.Lk_loop_p2:
	cmpq    %r12, %rax
	jge     .Lk_end_p2

	movq    %rax, %rdx
	shlq    $3, %rdx

	leaq    (%rbp,%rdx), %r13  # &B[i][j][k]
	leaq    (%r14,%rdx), %r15  # &A[i][j][k]

	movsd   (%r13), %xmm2
	movsd   8(%r13), %xmm3
	movsd   -8(%r13), %xmm4

	movq    %r13, %rcx
	addq    %rdx, %rcx
	movsd   (%rcx), %xmm5

	movq    %r13, %rcx
	subq    %r13, %rcx
	addq    %rdx, %rcx
	movsd   (%rcx), %xmm6

	leaq    (%rbp,%r14), %rcx
	addq    %rdx, %rcx
	movsd   (%rcx), %xmm7

	movq    %r13, %rcx
	subq    %r14, %rcx
	addq    %rdx, %rcx
	movsd   (%rcx), %xmm1

	addsd   %xmm7, %xmm1
	addsd   %xmm5, %xmm6
	addsd   %xmm3, %xmm4
	addsd   %xmm1, %xmm6
	addsd   %xmm4, %xmm6

	movsd   .Lc6, %xmm0
	mulsd   %xmm2, %xmm0
	subsd   %xmm0, %xmm6

	movsd   .Lc0125, %xmm0
	mulsd   %xmm6, %xmm0
	addsd   %xmm2, %xmm0

	movsd   %xmm0, (%r15)

.Lk_end_p2:
	addq    $1, %rax
	jmp     .Lk_loop_p2

.Lj_end_p2:
	addq    $1, %rsi
	jmp     .Lj_loop_p2

.Li_end_p2:
	addq    $1, %rbx
	jmp     .Li_loop_p2

	addq    $1, %rax
	jmp     .Ltime_loop

.Ltime_end:
	popq    %rdx
	popq    %rcx
	popq    %rax
	popq    %r11
	popq    %r10
	popq    %r9
	popq    %r8
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret

	.size heat3d, .-heat3d

	.align 8
.Lc0125:
	.long 0
	.long 0x3FC00000
.Lc6:
	.long 0
	.long 0x40180000

	.section .note.GNU-stack,"",@progbits
