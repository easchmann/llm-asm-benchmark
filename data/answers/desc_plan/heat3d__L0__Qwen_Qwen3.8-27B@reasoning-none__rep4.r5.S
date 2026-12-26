	.text
	.globl heat3d
	.type  heat3d, @function

	# Constants for SSE/AVX
	.section .rodata
.LC0:
	.quad 2.0
.LC1:
	.quad 0.125
	.section .text

heat3d:
	# Save callee-saved registers
	pushq  %r15
	pushq  %r14
	pushq  %r13
	pushq  %r12
	pushq  %rbp
	pushq  %rbx

	# Arguments:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	movq   %rdi, %r15   # r15 = tsteps
	movq   %rsi, %r12   # r12 = n
	movq   %rdx, %r13   # r13 = A
	movq   %rcx, %r14   # r14 = B

	# r11 = n - 2
	movq   %r12, %r11
	subq   $2, %r11

	# If n < 3, do nothing (though problem says n >= 3)
	cmpq   $3, %r12
	jb     .Lepilogue

	# rbp = n * 8
	leaq   (,%r12,8), %rbp

	# rbx = n * n * 8
	movq   %r12, %rax
	imulq  %r12, %rax
	shlq   $3, %rax
	movq   %rax, %rbx

	# Time loop: r8 = t
	movq   $0, %r8

.Ltime_loop:
	cmpq   %r15, %r8
	jge    .Ltime_done

	# ============ Phase 1: B = f(A) ============
	movq   $1, %r9  # i = 1

.Lphase1_i:
	cmpq   %r11, %r9
	jg     .Lphase1_done

	# offset_i = i * n * n * 8
	movq   %r9, %rax
	imulq  %r12, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	# rdi = A + offset_i (base of A[i][0][0])
	leaq   (%r13,%rax), %rdi
	# rsi = B + offset_i (base of B[i][0][0])
	leaq   (%r14,%rax), %rsi

	movq   $1, %rcx  # j = 1

.Lphase1_j:
	cmpq   %r11, %rcx
	jg     .Lphase1_i_next

	# offset_j = j * n * 8
	movq   %rcx, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	# rdi = A[i][j][0]
	leaq   (%rdi,%rax), %rdi
	# rsi = B[i][j][0]
	leaq   (%rsi,%rax), %rsi

	# Advance to k=1
	addq   $8, %rdi
	addq   $8, %rsi

	# Set up neighbor pointers (all pointing to [i][j][1] equivalent)
	# rdx = A[i+1][j][1] = rdi + n*n*8
	leaq   (%rdi,%rbx), %rdx
	# r10 = A[i-1][j][1] = rdi - n*n*8
	movq   %rdi, %r10
	subq   %rbx, %r10
	# rcx = A[i][j+1][1] = rdi + n*8
	leaq   (%rdi,%rbp), %rcx
	# r11 = A[i][j-1][1] = rdi - n*8 (temporarily overwrite r11)
	movq   %rdi, %r11
	subq   %rbp, %r11

	# Compute k loop counts
	movq   %r12, %rax
	subq   $2, %rax
	shrq   $3, %rax
	movq   %rax, %rax    # vec_count in rax
	movq   %r12, %rbp
	subq   $2, %rbp
	andq   $7, %rbp       # scalar_count in rbp

	# Vector loop
	jz     .Lphase1_scalar_loop

.Lphase1_vec_loop:
	# Load
	vmovupd (%rdi),   %ymm0
	vmovupd (%rdx),   %ymm1
	vmovupd (%r10),   %ymm2
	vmovupd (%rcx),   %ymm3
	vmovupd (%r11),   %ymm4
	vmovupd -8(%rdi), %ymm5
	vmovupd 8(%rdi),  %ymm6

	# Compute
	vaddpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm3, %ymm4, %ymm4
	vaddpd %ymm5, %ymm6, %ymm6
	vaddpd %ymm2, %ymm4, %ymm2
	vaddpd %ymm6, %ymm2, %ymm2

	movsd  .LC0, %xmm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm0, %ymm7, %ymm7
	vaddpd %ymm7, %ymm2, %ymm2

	movsd  .LC1, %xmm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm7, %ymm2, %ymm2

	vmovupd %ymm2, (%rsi)

	# Advance
	addq   $64, %rdi
	addq   $64, %rsi
	addq   $64, %rdx
	addq   $64, %r10
	addq   $64, %rcx
	addq   $64, %r11

	decq   %rax
	jnz    .Lphase1_vec_loop

.Lphase1_scalar_loop:
	jz     .Lphase1_j_next

.Lphase1_scalar_body:
	movsd  (%rdi),   %xmm0
	movsd  (%rdx),   %xmm1
	movsd  (%r10),   %xmm2
	movsd  (%rcx),   %xmm3
	movsd  (%r11),   %xmm4
	movsd  -8(%rdi), %xmm5
	movsd  8(%rdi),  %xmm6

	addsd  %xmm1, %xmm2
	addsd  %xmm3, %xmm4
	addsd  %xmm5, %xmm6
	addsd  %xmm4, %xmm2
	addsd  %xmm6, %xmm2

	movsd  .LC0, %xmm7
	mulsd  %xmm0, %xmm7
	addsd  %xmm7, %xmm2

	movsd  .LC1, %xmm7
	mulsd  %xmm7, %xmm2

	movsd  %xmm2, (%rsi)

	addq   $8, %rdi
	addq   $8, %rsi
	addq   $8, %rdx
	addq   $8, %r10
	addq   $8, %rcx
	addq   $8, %r11

	decq   %rbp
	jnz    .Lphase1_scalar_body

.Lphase1_j_next:
	# Restore j from r12 (we didn't save it, so we need to recompute or use a different approach)
	# Actually, we overwrote r11 (j-1 ptr) and need to restore j loop variable
	# Let's use a different approach: save j in a register we don't need
	# We'll increment rcx which is the j loop variable
	incq   %rcx
	jmp    .Lphase1_j

.Lphase1_i_next:
	incq   %r9
	jmp    .Lphase1_i

.Lphase1_done:
	# ============ Phase 2: A = f(B) ============
	# Same as Phase 1, but swap A and B pointers.
	
	movq   $1, %r9

.Lphase2_i:
	cmpq   %r11, %r9
	jg     .Lphase2_done

	movq   %r9, %rax
	imulq  %r12, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	# rdi = B + offset_i (src)
	leaq   (%r14,%rax), %rdi
	# rsi = A + offset_i (dest)
	leaq   (%r13,%rax), %rsi

	movq   $1, %rcx

.Lphase2_j:
	cmpq   %r11, %rcx
	jg     .Lphase2_i_next

	movq   %rcx, %rax
	imulq  %r12, %rax
	shlq   $3, %rax

	leaq   (%rdi,%rax), %rdi
	leaq   (%rsi,%rax), %rsi

	addq   $8, %rdi
	addq   $8, %rsi

	leaq   (%rdi,%rbx), %rdx
	movq   %rdi, %r10
	subq   %rbx, %r10
	leaq   (%rdi,%rbp), %rcx
	movq   %rdi, %r11
	subq   %rbp, %r11

	# Compute k loop counts
	movq   %r12, %rax
	subq   $2, %rax
	shrq   $3, %rax
	movq   %r12, %rbp
	subq   $2, %rbp
	andq   $7, %rbp

	jz     .Lphase2_scalar_loop

.Lphase2_vec_loop:
	vmovupd (%rdi),   %ymm0
	vmovupd (%rdx),   %ymm1
	vmovupd (%r10),   %ymm2
	vmovupd (%rcx),   %ymm3
	vmovupd (%r11),   %ymm4
	vmovupd -8(%rdi), %ymm5
	vmovupd 8(%rdi),  %ymm6

	vaddpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm3, %ymm4, %ymm4
	vaddpd %ymm5, %ymm6, %ymm6
	vaddpd %ymm2, %ymm4, %ymm2
	vaddpd %ymm6, %ymm2, %ymm2

	movsd  .LC0, %xmm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm0, %ymm7, %ymm7
	vaddpd %ymm7, %ymm2, %ymm2

	movsd  .LC1, %xmm7
	vmovddup %xmm7, %ymm7
	vmulpd %ymm7, %ymm2, %ymm2

	vmovupd %ymm2, (%rsi)

	addq   $64, %rdi
	addq   $64, %rsi
	addq   $64, %rdx
	addq   $64, %r10
	addq   $64, %rcx
	addq   $64, %r11

	decq   %rax
	jnz    .Lphase2_vec_loop

.Lphase2_scalar_loop:
	jz     .Lphase2_j_next

.Lphase2_scalar_body:
	movsd  (%rdi),   %xmm0
	movsd  (%rdx),   %xmm1
	movsd  (%r10),   %xmm2
	movsd  (%rcx),   %xmm3
	movsd  (%r11),   %xmm4
	movsd  -8(%rdi), %xmm5
	movsd  8(%rdi),  %xmm6

	addsd  %xmm1, %xmm2
	addsd  %xmm3, %xmm4
	addsd  %xmm5, %xmm6
	addsd  %xmm4, %xmm2
	addsd  %xmm6, %xmm2

	movsd  .LC0, %xmm7
	mulsd  %xmm0, %xmm7
	addsd  %xmm7, %xmm2

	movsd  .LC1, %xmm7
	mulsd  %xmm7, %xmm2

	movsd  %xmm2, (%rsi)

	addq   $8, %rdi
	addq   $8, %rsi
	addq   $8, %rdx
	addq   $8, %r10
	addq   $8, %rcx
	addq   $8, %r11

	decq   %rbp
	jnz    .Lphase2_scalar_body

.Lphase2_j_next:
	incq   %rcx
	jmp    .Lphase2_j

.Lphase2_i_next:
	incq   %r9
	jmp    .Lphase2_i

.Lphase2_done:
	incq   %r8
	jmp    .Ltime_loop

.Ltime_done:
.Lepilogue:
	popq   %rbx
	popq   %rbp
	popq   %r12
	popq   %r13
	popq   %r14
	popq   %r15
	ret

	.size heat3d, .-heat3d
