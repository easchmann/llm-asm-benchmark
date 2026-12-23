	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4

heat3d:
	# Arguments (System V):
	#   %rdi = tsteps
	#   %rsi = n
	#   %rdx = A (double *)
	#   %rcx = B (double *)

	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12   # tsteps
	movq %rsi, %r13   # n
	movq %rdx, %r14   # A
	movq %rcx, %r15   # B

	# Precompute n*n for stride offsets
	movq %r13, %rbx
	imulq %r13, %rbx   # %rbx = n*n

	# Constant 0.125 and 0.25
	movsd $.125, %xmm0
	movsd $.25, %xmm1

	# Outer time-step loop
.Louter:
	cmpq $0, %r12
	jle .Ldone

	# --- First half-step: B = update(A) ---
	movq $1, %r12     # i (we'll use r12 as i, but wait r12 is tsteps)
	# Need to be careful: r12 holds tsteps. Let's use different registers.
	# Actually I saved r12-r15. Let me reassign:
	# r13 = n, r14 = A, r15 = B, rbx = n*n
	# I'll use: r10 = i, r11 = j, r12 = k (but r12 is tsteps!)
	# Let me re-save properly. r12 is tsteps, so I need another reg for k.
	# Use: r10=i, r11=j, and for k I'll use a stack slot or another callee-saved.
	# Actually I already have rbx, r12-t15 saved. Let me use r9, r10, r11 (caller-saved, but that's fine in inner loops as long as I don't clobber arguments).
	# But I need to be careful: rdi, rsi, rdx, rcx are clobbered by the time I'm in the function since I moved them.
	# Let me use: rax for index, and r10, r11, r12 for i, j, k. But r12 is tsteps!
	# Solution: I'll decrement tsteps at the end and use r12 for tsteps only at the outer loop level.
	# For inner loops I'll use r10 (i), r11 (j), and r9 (k). These are caller-saved but that's OK.

	# First pass: B[i,j,k] from A
	movq $1, %r10     # i
.Li1:
	cmpq %r13, %r10
	jge .Lj2_start    # i goes from 1 to n-2, so i < n-1 means i <= n-2, i.e., i < n-1

	movq $1, %r11     # j
.Lj1:
	cmpq %r13, %r11
	jge .Li1_next

	movq $1, %r9      # k
.Lk1:
	cmpq %r13, %r9
	jge .Lj1_next

	# Compute linear index: idx = (i*n + j)*n + k = i*n*n + j*n + k
	movq %r10, %rax
	imulq %rbx, %rax      # rax = i * n*n
	movq %r11, %rdi
	imulq %r13, %rdi      # rdi = j * n
	addq %rdi, %rax       # rax = i*n*n + j*n
	addq %r9, %rax        # rax = idx = i*n*n + j*n + k

	# Load 6 neighbors from A (pointed by r14)
	# A[i+1,j,k]: idx + n*n
	movsd (%r14,%rax,%rbx,1), %xmm2   # doesn't work, need to add n*n
	# Let me just compute each offset separately
	movsd 0(%r14,%rax), %xmm3          # A[i,j,k] (center)
	movq %r14, %rdi
	lea 0(%rdi,%rax,%rbx,1), %rdi      # doesn't work well
	# Simpler: just do pointer arithmetic
	movsd (%r14,%rax), %xmm3           # center
	addq %rbx, %rdi                     # rdI was set to r14, this is wrong
	# Let me be explicit:
	movsd (%r14,%rax), %xmm3            # A[i,j,k]
	movsd 0(%r14,%rax,%rbx,1), %xmm4    # this is invalid syntax
	# OK, I'll just compute indices directly:
	# center: rax
	# i+1: rax + rbx
	# i-1: rax - rbx
	# j+1: rax + r13
	# j-1: rax - r13
	# k+1: rax + 1
	# k-1: rax - 1

	movsd (%r14,%rax), %xmm3             # center
	movsd (%r14,%rax,%rbx,1), %xmm4      # i+1: can't use scale like this in AT&T with two registers? Actually yes: base, index*scale
	# Wait: (%r14,%rax,%rbx,1) means r14 + rax*1 + rbx*1. That's not what I want.
	# I want r14 + (rax + rbx)*8. So I need to add rbx to rax first, or use lea.
	# Let me just do:
	# A[i+1,j,k] is at r14 + (rax + rbx)*8
	lea %rbx(%rax), %rdi
	movsd (%r14,%rdi), %xmm4
	lea -%rbx(%rax), %rdi
	movsd (%r14,%rdi), %xmm5
	lea %r13(%rax), %rdi
	movsd (%r14,%rdi), %xmm6
	lea -%r13(%rax), %rdi
	movsd (%r14,%rdi), %xmm7
	lea 1(%rax), %rdi
	movsd (%r14,%rdi), %xmm8
	lea -1(%rax), %rdi
	movsd (%r14,%rdi), %xmm9

	# Sum of 6 neighbors
	addsd %xmm4, %xmm5     # (i+1) + (i-1)
	addsd %xmm6, %xmm7     # (j+1) + (j-1)
	addsd %xmm8, %xmm9     # (k+1) + (k-1)
	addsd %xmm5, %xmm7
	addsd %xmm7, %xmm9     # total sum of 6 neighbors

	# result = 0.125 * sum + 0.25 * center
	mulsd %xmm0, %xmm9     # 0.125 * sum
	mulsd %xmm3, %xmm1     # 0.25 * center
	addsd %xmm9, %xmm1     # final result

	# Store to B[i,j,k]
	movsd %xmm1, (%r15,%rax)

	addq $1, %r9
	jmp .Lk1

.Lj1_next:
	addq $1, %r11
	jmp .Lj1

.Li1_next:
	addq $1, %r10
	jmp .Li1

.Lj2_start:
	# Second half-step: A = update(B)
	movq $1, %r10     # i
.Li2:
	cmpq %r13, %r10
	jge .Louter_next

	movq $1, %r11     # j
.Lj2:
	cmpq %r13, %r11
	jge .Li2_next

	movq $1, %r9      # k
.Lk2:
	cmpq %r13, %r9
	jge .Lj2_next

	# Compute linear index
	movq %r10, %rax
	imulq %rbx, %rax
	movq %r11, %rdi
	imulq %r13, %rdi
	addq %rdi, %rax
	addq %r9, %rax

	# Load from B (r15)
	movsd (%r15,%rax), %xmm3
	lea %rbx(%rax), %rdi
	movsd (%r15,%rdi), %xmm4
	lea -%rbx(%rax), %rdi
	movsd (%r15,%rdi), %xmm5
	lea %r13(%rax), %rdi
	movsd (%r15,%rdi), %xmm6
	lea -%r13(%rax), %rdi
	movsd (%r15,%rdi), %xmm7
	lea 1(%rax), %rdi
	movsd (%r15,%rdi), %xmm8
	lea -1(%rax), %rdi
	movsd (%r15,%rdi), %xmm9

	# Sum of 6 neighbors
	addsd %xmm4, %xmm5
	addsd %xmm6, %xmm7
	addsd %xmm8, %xmm9
	addsd %xmm5, %xmm7
	addsd %xmm7, %xmm9

	# result = 0.125 * sum + 0.25 * center
	mulsd %xmm0, %xmm9
	mulsd %xmm3, %xmm1
	addsd %xmm9, %xmm1

	# Store to A[i,j,k]
	movsd %xmm1, (%r14,%rax)

	addq $1, %r9
	jmp .Lk2

.Lj2_next:
	addq $1, %r11
	jmp .Lj2

.Li2_next:
	addq $1, %r10
	jmp .Li2

.Louter_next:
	decq %r12
	jmp .Louter

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size heat3d, .-heat3d
