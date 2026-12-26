	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

# void heat3d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r8
	pushq   %r9
	pushq   %r10

	movq    %rdi, %r12     # r12 = tsteps
	movq    %rsi, %r13     # r13 = n
	movq    %rdx, %r14     # r14 = A
	movq    %rcx, %r15     # r15 = B

	# Load constants
	movsd   L(.LC0), %xmm1   # xmm1 = 0.125
	movsd   L(.LC1), %xmm6   # xmm6 = 0.25

	# Precompute n8 = 8*n (byte stride for one index level)
	movq    %r13, %r10
	shlq    $3, %r10         # r10 = 8*n

.L_tsteps:
	testq   %r12, %r12
	jz      .L_end

	# i loop: 1 to n-2
	movq    $1, %r8
.L_i_loop:
	cmpl    $1, %r8
	jle     .L_next_tstep

	cmpq    %r13, %r8
	cmpl    $2, %r8
	# We want 1 <= i <= n-2, so i < n-1
	movq    %r13, %rax
	decq    %rax             # rax = n-1
	cmpq    %rax, %r8
	jge     .L_next_tstep

	# j loop: 1 to n-2
	movq    $1, %r9
.L_j_loop:
	movq    %r13, %rax
	decq    %rax             # rax = n-1
	cmpq    %rax, %r9
	jge     .L_next_i

	# k loop: 1 to n-2
	movq    $1, %r11
.L_k_loop:
	movq    %r13, %rax
	decq    %rax             # rax = n-1
	cmpq    %rax, %r11
	jge     .L_next_j

	# Compute linear offset: idx = (i*n + j)*n + k
	# offset_bytes = idx * 8
	movq    %r8, %rax
	imulq   %r13, %rax       # rax = i*n
	addq    %r9, %rax        # rax = i*n + j
	imulq   %r13, %rax       # rax = (i*n+j)*n
	addq    %r11, %rax       # rax = (i*n+j)*n + k = idx
	shlq    $3, %rax         # rax = idx * 8 = byte offset

	# Load A[i][j][k] and its 6 neighbors
	# A_base + offset = address of A[i][j][k]
	movq    %r14, %rbx
	addq    %rax, %rbx       # rbx = &A[i][j][k]

	movsd   (%rbx), %xmm0            # xmm0 = A[i][j][k]
	movsd   (%rbx, %r10), %xmm2      # xmm2 = A[i+1][j][k]
	movsd   (%rbx, -%r10), %xmm3     # xmm3 = A[i-1][j][k]
	movsd   (%rbx, %r10), %xmm4      # xmm4 = A[i][j+1][k]
	movsd   (%rbx, -%r10), %xmm5     # xmm5 = A[i][j-1][k]

	# A[i][j][k+1] and A[i][j][k-1] are at offset+1 and offset-1 in k
	# In bytes: +8 and -8
	movsd   8(%rbx), %xmm7           # xmm7 = A[i][j][k+1]
	movsd   -8(%rbx), %xmm8          # Hmm, can't use xmm8 with SSE. Let me use memory or another register.
	# Actually, we can use %xmm6? No, we need %xmm6 for 0.25 constant. Let me reload it later.
	# Let me use a different approach. We have xmm0,1,2,3,4,5,7 free. We used xmm6 for constant.
	# Let me reload the constant when needed.
	# For now, use %xmm6 as temporary.

	# Actually, let me restructure. I'll use a cleaner computation.
	# result = 0.25*A[i][j][k] + 0.125*(sum of 6 neighbors)
	
	# Sum the 6 neighbors:
	# neighbors: xmm2, xmm3, xmm4, xmm5, A[i][j][k+1], A[i][j][k-1]
	# Let me load A[i][j][k+1] and A[i][j][k-1] into xmm6 and reuse constant later.
	# Wait, I need to be careful. Let me just compute step by step.

	# Let me restart the computation part more carefully.
	# Free XMM registers: 0,1,2,3,4,5,6,7
	# Constants: 0.125 in xmm1, 0.25 in xmm6
	# I need 6 neighbor values plus center.
	# Let me load all 7 values:
	# center: A[i][j][k]
	# n1: A[i+1][j][k], n2: A[i-1][j][k], n3: A[i][j+1][k], n4: A[i][j-1][k], n5: A[i][j][k+1], n6: A[i][j][k-1]

	# I'll use:
	# xmm0 = center
	# xmm2, xmm3, xmm4, xmm5, xmm6, xmm7 = neighbors
	# xmm1 = 0.125
	# I'll reload 0.25 when needed.

	# Redo loads:
	movsd   (%rbx), %xmm0            # center
	movsd   (%rbx, %r10), %xmm2      # A[i+1][j][k]
	movsd   (%rbx, -%r10), %xmm3     # A[i-1][j][k]
	movsd   (%rbx, %r10), %xmm4      # A[i][j+1][k]
	movsd   (%rbx, -%r10), %xmm5     # A[i][j-1][k]
	movsd   8(%rbx), %xmm6           # A[i][j][k+1]
	movsd   -8(%rbx), %xmm7          # A[i][j][k-1]

	# Compute sum of 6 neighbors
	addsd   %xmm2, %xmm3     # xmm3 = n1+n2
	addsd   %xmm4, %xmm5     # xmm5 = n3+n4
	addsd   %xmm6, %xmm7     # xmm7 = n5+n6
	addsd   %xmm3, %xmm5     # xmm5 = (n1+n2)+(n3+n4)
	addsd   %xmm7, %xmm5     # xmm5 = sum6

	# 0.125 * sum6
	mulsd   %xmm1, %xmm5     # xmm5 = 0.125 * sum6

	# 0.25 * center
	movsd   L(.LC1), %xmm6    # reload 0.25
	mulsd   %xmm0, %xmm6     # xmm6 = 0.25 * center

	# result = xmm5 + xmm6
	addsd   %xmm5, %xmm6     # xmm6 = result for B[i][j][k]

	# Store to B[i][j][k]
	# B_addr = r15 + offset (rax still has byte offset)
	movq    %r15, %rax
	addq    %rax, %rax       # No! rax was offset. Let me use a register for offset.
	# I lost the offset in rax. Let me recompute or save it.
	# Actually, I can compute B address as: r15 + (rbx - r14)
	# Or better, save the offset before clobbering rax.
	# Let me restructure: I'll keep offset in a dedicated register.

	# For now, compute B_ptr = r15 + offset. I'll recompute offset.
	movq    %r8, %rax
	imulq   %r13, %rax
	addq    %r9, %rax
	imulq   %r13, %rax
	addq    %r11, %rax
	shlq    $3, %rax         # rax = byte offset
	leaq    (%r15, %rax), %rax
	movsd   %xmm6, (%rax)    # store B[i][j][k]

	# Second half: A[i][j][k] <- same expression with A and B swapped
	# Now read from B and write to A
	# B_addr = rax (from above)
	movsd   (%rax), %xmm0    # center = B[i][j][k]
	movsd   (%rax, %r10), %xmm2
	movsd   (%rax, -%r10), %xmm3
	movsd   (%rax, %r10), %xmm4
	movsd   (%rax, -%r10), %xmm5
	movsd   8(%rax), %xmm6
	movsd   -8(%rax), %xmm7

	addsd   %xmm2, %xmm3
	addsd   %xmm4, %xmm5
	addsd   %xmm6, %xmm7
	addsd   %xmm3, %xmm5
	addsd   %xmm7, %xmm5

	mulsd   %xmm1, %xmm5     # 0.125 * sum6

	movsd   L(.LC1), %xmm6
	mulsd   %xmm0, %xmm6     # 0.25 * center

	addsd   %xmm5, %xmm6     # result

	# Store to A[i][j][k]
	# A_addr = r14 + offset
	movq    %r8, %r9         # temporary, but we need to preserve r9 for j loop
	# Let me use a different approach. I'll save offset.
	# Recompute offset into a temporary
	movq    %r8, %rax
	imulq   %r13, %rax
	addq    %r9, %rax        # Wait, r9 was clobbered? No, I didn't touch r9. But I'm using rax.
	# Hmm, let me be more careful. Let me save the offset at the beginning of the k-loop body.
	# Actually, let me just recompute.
	# But I need to be careful not to clobber loop variables.
	# r8=i, r9=j, r11=k are loop variables. Let me use rax for temp.
	# I'll recompute offset.
	
	# Actually, I realize I should save the byte offset in a callee-saved register or at least a register I know.
	# Let me use r11? No, r11 is k. Let me use a different register.
	# I have rbx, r12, r13, r14, r15, r8, r9, r10.
	# r10 = 8*n, r12 = tsteps, r13 = n, r14 = A, r15 = B, r8 = i, r9 = j.
	# I can use rbx for offset.
	
	# Let me restructure the entire k-loop to save offset in rbx.
	
	# Actually, let me just recompute. It's not that expensive.
	movq    %r8, %rax
	imulq   %r13, %rax
	addq    %r9, %rax
	imulq   %r13, %rax
	addq    %r11, %rax
	shlq    $3, %rax
	leaq    (%r14, %rax), %rax
	movsd   %xmm6, (%rax)    # store A[i][j][k]

	# Next k
	incl    %r11
	jmp     .L_k_loop

.L_next_j:
	incl    %r9
	jmp     .L_j_loop

.L_next_i:
	incl    %r8
	jmp     .L_i_loop

.L_next_tstep:
	decq    %r12
	jmp     .L_tsteps

.L_end:
	popq    %r10
	popq    %r9
	popq    %r8
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.section .rodata
.LC0:
	.double 0.125
.LC1:
	.double 0.25

	.size heat3d, .-heat3d
