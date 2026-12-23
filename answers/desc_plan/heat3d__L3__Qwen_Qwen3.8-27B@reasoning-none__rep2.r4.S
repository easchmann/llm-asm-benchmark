	.text
	.globl heat3d
	.p2align 4
	.type heat3d, @function

heat3d:
	# System V ABI:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A (double*)
	# %rcx = B (double*)

	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Check for early exit
	testq   %rdi, %rdi
	jle     .Ldone

	cmpl    $3, %esi
	jl      .Ldone

	# Set up registers
	movq    %rdi, %rax    # tsteps (outer loop counter)
	movq    %rsi, %r8     # n

	# Pre-compute strides in bytes
	# r9 = n * 8
	movq    %rsi, %r9
	shlq    $3, %r9       # n * 8

	# r11 = n * n
	movq    %rsi, %r11
	imulq   %rsi, %r11    # n * n

	# r10 = n * n * 8
	movq    %r11, %r10
	shlq    $3, %r10      # n * n * 8

	# limit = n - 2
	leaq    -2(%r8), %r12

	# Main time loop
.Ltime_loop:
	decq    %rax
	jl      .Ldone

	# Phase 1: A -> B
	# src = A (%rdx), dst = B (%rcx)
	movq    $1, %rbx        # i = 1
.Li_loop_b:
	cmpq    %rbx, %r12
	ja      .Li_loop_b_done

	# Calculate base offset for i: i * n*n*8
	movq    %rbx, %rax
	imulq   %r10, %rax      # %rax = i * n*n*8

	# Base pointers for this i
	leaq    (%rdx, %rax), %r13  # %r13 = A + i*n*n*8
	leaq    (%rcx, %rax), %r14  # %r14 = B + i*n*n*8

	# j loop
	movq    $1, %r11        # j = 1
.Lj_loop_b:
	cmpq    %r11, %r12
	ja      .Lj_loop_b_done

	# Calculate offset for j: j * n*8
	movq    %r11, %rax
	imulq   %r9, %rax       # %rax = j * n*8

	# Pointers for k=0
	leaq    (%r13, %rax), %r13  # %r13 = A + (i*n+j)*n*8 (A_ij0)
	leaq    (%r14, %rax), %r10  # %r10 = B + (i*n+j)*n*8 (B_ij0)

	# k loop
	movq    $1, %r15
.Lk_loop_b:
	cmpq    %r15, %r12
	ja      .Lk_loop_b_done

	# Calculate A pointer: A_ij0 + k*8
	# Use %rax as temporary
	movq    %r15, %rax
	shlq    $3, %rax
	leaq    (%r13, %rax), %rax  # %rax = A + (i*n+j)*n + k

	# Load values
	movupd  (%rax), %xmm0      # A[k]
	subq    $8, %rax
	movupd  (%rax), %xmm1      # A[k-1]
	addq    $16, %rax          # %rax = A[k+1]
	movupd  (%rax), %xmm2      # A[k+1]
	subq    $8, %rax           # %rax = A[k]

	# A[k-n]
	subq    %r9, %rax
	movupd  (%rax), %xmm3      # A[k-n]
	addq    %r9, %rax

	# A[k+n]
	addq    %r9, %rax
	movupd  (%rax), %xmm4      # A[k+n]
	subq    %r9, %rax

	# A[k-n*n]
	subq    %r10, %rax
	movupd  (%rax), %xmm5      # A[k-n*n]
	addq    %r10, %rax

	# A[k+n*n]
	addq    %r10, %rax
	movupd  (%rax), %xmm6      # A[k+n*n]
	subq    %r10, %rax         # %rax = A[k]

	# Save A[k]
	movsd   %xmm0, %xmm7

	# Compute laplacian
	addsd   %xmm2, %xmm1       # A[k-1] + A[k+1]
	addsd   %xmm4, %xmm3       # A[k-n] + A[k+n]
	addsd   %xmm6, %xmm5       # A[k-n*n] + A[k+n*n]
	addsd   %xmm3, %xmm1       # sum of k and j directions
	addsd   %xmm5, %xmm1       # total sum of neighbors

	mulsd   .LC0(%rip), %xmm0  # 6.0 * A[k]
	subsd   %xmm0, %xmm1       # laplacian

	mulsd   .LC1(%rip), %xmm1  # 0.125 * laplacian
	addsd   %xmm7, %xmm1       # A[k] + 0.125 * laplacian

	# Store to B
	movq    %r15, %rax
	shlq    $3, %rax
	leaq    (%r10, %rax), %rax
	movupd  %xmm1, (%rax)

	incq    %r15
	jmp     .Lk_loop_b
.Lk_loop_b_done:

	# Next j
	incq    %r11
	jmp     .Lj_loop_b
.Lj_loop_b_done:

	# Next i
	incq    %rbx
	jmp     .Li_loop_b
.Li_loop_b_done:

	# Phase 2: B -> A
	# src = B (%rcx), dst = A (%rdx)
	movq    $1, %rbx        # i = 1
.Li_loop_a:
	cmpq    %rbx, %r12
	ja      .Li_loop_a_done

	# Calculate base offset for i: i * n*n*8
	movq    %rbx, %rax
	imulq   %r10, %rax      # %rax = i * n*n*8

	# Base pointers for this i (src is B, dst is A)
	leaq    (%rcx, %rax), %r13  # %r13 = B + i*n*n*8 (src)
	leaq    (%rdx, %rax), %r14  # %r14 = A + i*n*n*8 (dst)

	# j loop
	movq    $1, %r11        # j = 1
.Lj_loop_a:
	cmpq    %r11, %r12
	ja      .Lj_loop_a_done

	# Calculate offset for j: j * n*8
	movq    %r11, %rax
	imulq   %r9, %rax       # %rax = j * n*8

	# Pointers for k=0
	leaq    (%r13, %rax), %r13  # %r13 = src_ij0
	leaq    (%r14, %rax), %r10  # %r10 = dst_ij0

	# k loop
	movq    $1, %r15
.Lk_loop_a:
	cmpq    %r15, %r12
	ja      .Lk_loop_a_done

	# Calculate src pointer
	movq    %r15, %rax
	shlq    $3, %rax
	leaq    (%r13, %rax), %rax  # %rax = src + (i*n+j)*n + k

	# Load values
	movupd  (%rax), %xmm0      # src[k]
	subq    $8, %rax
	movupd  (%rax), %xmm1      # src[k-1]
	addq    $16, %rax          # %rax = src[k+1]
	movupd  (%rax), %xmm2      # src[k+1]
	subq    $8, %rax           # %rax = src[k]

	# src[k-n]
	subq    %r9, %rax
	movupd  (%rax), %xmm3
	addq    %r9, %rax

	# src[k+n]
	addq    %r9, %rax
	movupd  (%rax), %xmm4
	subq    %r9, %rax

	# src[k-n*n]
	subq    %r10, %rax
	movupd  (%rax), %xmm5
	addq    %r10, %rax

	# src[k+n*n]
	addq    %r10, %rax
	movupd  (%rax), %xmm6
	subq    %r10, %rax         # %rax = src[k]

	# Save src[k]
	movsd   %xmm0, %xmm7

	# Compute laplacian
	addsd   %xmm2, %xmm1
	addsd   %xmm4, %xmm3
	addsd   %xmm6, %xmm5
	addsd   %xmm3, %xmm1
	addsd   %xmm5, %xmm1

	mulsd   .LC0(%rip), %xmm0
	subsd   %xmm0, %xmm1

	mulsd   .LC1(%rip), %xmm1
	addsd   %xmm7, %xmm1

	# Store to dst
	movq    %r15, %rax
	shlq    $3, %rax
	leaq    (%r10, %rax), %rax
	movupd  %xmm1, (%rax)

	incq    %r15
	jmp     .Lk_loop_a
.Lk_loop_a_done:

	# Next j
	incq    %r11
	jmp     .Lj_loop_a
.Lj_loop_a_done:

	# Next i
	incq    %rbx
	jmp     .Li_loop_a
.Li_loop_a_done:

	# Next timestep
	jmp     .Ltime_loop

.Ldone:
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.section .rodata
	.align 8
.LC0:
	.quad 0x4018000000000000  # 6.0
.LC1:
	.quad 0x3FC0000000000000  # 0.125

	.section .note.GNU-stack,"",@progbits
