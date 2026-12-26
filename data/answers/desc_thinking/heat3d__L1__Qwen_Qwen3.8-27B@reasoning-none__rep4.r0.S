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
	movq    %rdi, %r12     # tsteps
	movq    %rsi, %r13     # n
	movq    %rdx, %r14     # A
	movq    %rcx, %r15     # B

	# Precompute 0.125 as a double constant
	movsd   L(.LC0), %xmm1
	mulsd   %xmm1, %xmm1   # xmm1 = 0.015625 = 0.125^2 ... wait we need 0.125
	# Actually let's just load 0.125 directly
	movsd   L(.LC0), %xmm1   # xmm1 = 0.125

.L0:
	cmpq    $0, %r12
	je      .L_end

	movq    %r13, %r8        # i = 0
	movq    %r13, %r9        # j will be set inside

	# i from 1 to n-2
	movq    $1, %r8
.L_i:
	cmpq    %r13, %r8        # if i >= n-1, done (since we go up to n-2 inclusive, i < n-1)
	jge     .L_tsteps_done
	# i < n-1 means i <= n-2 which is what we want

	movq    $1, %r9          # j = 1
.L_j:
	cmpq    %r13, %r9
	jge     .L_next_i

	movq    $1, %r11         # k = 1
.L_k:
	cmpq    %r13, %r11
	jge     .L_next_j

	# Compute linear index for A[i][j][k] = (i*n + j)*n + k
	movq    %r13, %rax
	imulq   %r8, %rax        # rax = i * n
	addq    %r9, %rax        # rax = i*n + j
	imulq   %r13, %rax       # rax = (i*n+j)*n
	addq    %r11, %rax       # rax = (i*n+j)*n + k = idx
	salq    %rax, 3          # rax = idx * 8 (byte offset)

	# A[idx]
	movq    %r14, %rax
	addq    %rax, %rax       # wait, rax already has offset; add base
	# Actually: r14 + rax where rax was offset. Let me redo.
	# Let me recompute more carefully.

	# Let's use a cleaner approach:
	# offset = ((i*n + j)*n + k) * 8
	# A_ptr = r14 + offset
	# B_ptr = r15 + offset

	# Recompute offset
	movq    %r13, %rax
	imulq   %r8, %rax
	addq    %r9, %rax
	imulq   %r13, %rax
	addq    %r11, %rax
	salq    %rax, 3          # rax = byte offset

	# Load A[i][j][k]
	leaq    (%r14, %rax), %rbx
	movsd   (%rbx), %xmm0    # xmm0 = A[i][j][k]

	# Load A[i+1][j][k], A[i-1][j][k], A[i][j+1][k], A[i][j-1][k], A[i][j][k+1], A[i][j][k-1]
	# Each neighbor differs by n in linear index, so by n*8 = 8n bytes in memory.
	movq    %r13, %rax
	salq    %rax, 3          # rax = 8*n (byte stride for one index change)

	# A[i+1][j][k]
	leaq    (%rbx, %rax), %rax
	movsd   (%rax), %xmm2    # xmm2 = A[i+1][j][k]
	# A[i-1][j][k]
	leaq    (%rbx, -%rax), %rax
	movsd   (%rax), %xmm3    # xmm3 = A[i-1][j][k]

	# A[i][j+1][k]
	leaq    (%rbx, %rax), %rax   # wait, %rax now points to A[i-1][j][k], that's wrong.
	# Let me reload from rbx.

	# A[i+1][j][k] at rbx + 8n
	leaq    (%rbx, %rax), %rax   # rax = 8n, so this is rbx + 8n
	movsd   (%rax), %xmm2

	# A[i-1][j][k] at rbx - 8n
	leaq    (%rbx, -%rax), %rax
	movsd   (%rax), %xmm3

	# A[i][j+1][k] at rbx + 8n (same stride)
	leaq    (%rbx, %rax), %rax   # But rax = 8n still? After the leaq above, rax = rbx - 8n. 
	# I need to keep 8n in a separate register. Let me use r10 for the stride.

	# Redo with r10 = 8*n
	movq    %r13, %r10
	salq    %r10, 3          # r10 = 8*n

	# A[i][j][k] at rbx
	movsd   (%rbx), %xmm0

	# A[i+1][j][k]
	movsd   (%rbx, %r10), %xmm2
	# A[i-1][j][k]
	movsd   (%rbx, -%r10), %xmm3
	# A[i][j+1][k]
	movsd   (%rbx, %r10), %xmm4   # same offset as i+1, but that's wrong - j+1 is also +8n
	# Wait, both i+1 and j+1 add n to the linear index, so both are +8n bytes. That's correct.
	# But we already loaded that into xmm2. We need separate loads.
	
	# Let me just load all 6 neighbors separately:
	movsd   (%rbx, %r10), %xmm2     # A[i+1][j][k]
	movsd   (%rbx, -%r10), %xmm3    # A[i-1][j][k]
	movsd   (%rbx, %r10), %xmm4     # A[i][j+1][k]  (same +8n)
	movsd   (%rbx, -%r10), %xmm5    # A[i][j-1][k]  (same -8n)
	movsd   (%rbx, %r10), %xmm6     # A[i][j][k+1]  (same +8n)
	movsd   (%rbx, -%r10), %xmm7    # A[i][j][k-1]  (same -8n)

	# Now compute:
	# result = A[i][j][k] + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
	#                         + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
	#                         + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
	# 
	# = A[i][j][k] - 0.75*A[i][j][k] + 0.125*(sum of 6 neighbors)
	# = 0.25*A[i][j][k] + 0.125*(sum of 6 neighbors)
	#
	# Let me compute:
	# sum6 = A[i+1][j][k] + A[i-1][j][k] + A[i][j+1][k] + A[i][j-1][k] + A[i][j][k+1] + A[i][j][k-1]
	# result = 0.25 * A[i][j][k] + 0.125 * sum6

	# sum6:
	addsd   %xmm2, %xmm4     # xmm4 = A[i+1][j][k] + A[i][j+1][k]
	addsd   %xmm3, %xmm5     # xmm5 = A[i-1][j][k] + A[i][j-1][k]
	addsd   %xmm6, %xmm7     # xmm7 = A[i][j][k+1] + A[i][j][k-1]
	addsd   %xmm5, %xmm4     # xmm4 = (A[i+1]+A[i][j+1]) + (A[i-1]+A[i][j-1])
	addsd   %xmm7, %xmm4     # xmm4 = sum6

	# 0.125 * sum6
	mulsd   %xmm1, %xmm4     # xmm4 = 0.125 * sum6

	# 0.25 * A[i][j][k]
	movsd   %xmm0, %xmm5
	# 0.25 = 1/4, we can do: xmm5 = xmm0; then xmm5 = xmm5 + xmm5 (0.5), no that's not right.
	# 0.25 * x = x * 0.25. Let's use a constant or shift.
	# Actually, 0.25 = 0.125 * 2. So 0.25*x = 2 * (0.125*x).
	# Or just multiply by a constant.
	movsd   L(.LC1), %xmm5   # 0.25
	mulsd   %xmm0, %xmm5     # xmm5 = 0.25 * A[i][j][k]

	# result = xmm4 + xmm5
	addsd   %xmm4, %xmm5     # xmm5 = result

	# Store to B[i][j][k]
	movq    %r15, %rax
	addq    %rbx, %rax       # Wait, rbx is the address of A[i][j][k], not the offset.
	# I need to add the offset to B base. Let me recompute.
	# rbx = r14 + offset. I need r15 + offset.
	# offset = rbx - r14. So r15 + offset = r15 + rbx - r14.
	# Or I can save the offset. Let me just recompute.
	# Actually, I can do: leaq with B base.
	# Let me save the offset in a register.

	# I'll restructure: save the byte offset before using rbx.
	# For now, compute: B_ptr = r15 + (rbx - r14)
	subq    %r14, %rbx       # rbx = offset
	leaq    (%r15, %rbx), %rbx   # rbx = B[i][j][k] address
	movsd   %xmm5, (%rbx)

	# Now for the second part: A[i][j][k] <- same expression with A and B swapped.
	# So we read from B and write to A.
	# Load B[i][j][k] which we just stored.
	movsd   (%rbx), %xmm0    # B[i][j][k]

	# Load B[i+1][j][k], etc.
	movsd   (%rbx, %r10), %xmm2     # B[i+1][j][k]
	movsd   (%rbx, -%r10), %xmm3    # B[i-1][j][k]
	movsd   (%rbx, %r10), %xmm4     # B[i][j+1][k]
	movsd   (%rbx, -%r10), %xmm5    # B[i][j-1][k]
	movsd   (%rbx, %r10), %xmm6     # B[i][j][k+1]
	movsd   (%rbx, -%r10), %xmm7    # B[i][j][k-1]

	# sum6
	addsd   %xmm2, %xmm4
	addsd   %xmm3, %xmm5
	addsd   %xmm6, %xmm7
	addsd   %xmm5, %xmm4
	addsd   %xmm7, %xmm4

	mulsd   %xmm1, %xmm4     # 0.125 * sum6

	movsd   L(.LC1), %xmm5
	mulsd   %xmm0, %xmm5     # 0.25 * B[i][j][k]

	addsd   %xmm4, %xmm5     # result

	# Store to A[i][j][k]. We need A's address.
	# A_addr = r14 + offset. offset = rbx - r15 (current rbx is B[i][j][k]).
	subq    %r15, %rbx       # rbx = offset
	leaq    (%r14, %rbx), %rbx   # rbx = A[i][j][k] address
	movsd   %xmm5, (%rbx)

	# Next k
	addq    $1, %r11
	jmp     .L_k

.L_next_j:
	addq    $1, %r9
	jmp     .L_j

.L_next_i:
	addq    $1, %r8
	jmp     .L_i

.L_tsteps_done:
	decq    %r12
	jmp     .L0

.L_end:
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
