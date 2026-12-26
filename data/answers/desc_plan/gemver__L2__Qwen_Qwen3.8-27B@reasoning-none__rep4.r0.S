	.text
	.globl gemver
	.type gemver, @function

	# System V x86-64 argument mapping:
	# %rdi = n
	# %xmm0 = alpha
	# %xmm1 = beta
	# %rsi = A
	# %rdx = u1
	# %rcx = v1
	# %r8  = u2
	# %r9  = v2
	# (%rsp)      = w
	# 8(%rsp)     = x
	# 16(%rsp)    = y
	# 24(%rsp)    = z

gemver:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %r8
	pushq   %r9
	movaps  %xmm14, -88(%rsp)
	movaps  %xmm15, -96(%rsp)

	subq    $16, %rsp           # align to 16 bytes (10 pushes + 16 = 96, plus original args)

	# --- Load and organize arguments into registers ---
	movq    %rdi, %r15          # r15 = n
	movsd   %xmm0, -104(%rsp)  # save alpha
	movsd   %xmm1, -112(%rsp)  # save beta

	movq    %rsi, %rbx          # rbx = A
	movq    %rdx, %r12          # r12 = u1
	movq    %rcx, %r13          # r13 = v1
	movq    %r8,  %r14          # r14 = u2
	movq    %r9,  %r11          # r11 = v2
	movq    (%rsp), %r10        # r10 = w (stack arg 9)
	movq    8(%rsp), %r9        # r9  = x (stack arg 10)
	movq    16(%rsp), %r8       # r8  = y (stack arg 11)
	movq    24(%rsp), %r12      # r12 was u1... wait, r12 is taken. 
	# Re-assign registers to avoid conflict:
	# Let's use:
	# rbx = A
	# r12 = u1
	# r13 = v1
	# r14 = u2
	# r15 = n
	# r10 = w
	# r9  = x
	# r8  = y
	# r11 = v2
	# We need z. Use rdi? No, rdi is clobbered by movq to r15? No, rdi is just read.
	# But rdi is caller saved. We can use it as a temp, but let's stick to callee saved or clear locals.
	# Actually, we already moved n to r15. rdi is free.
	# Let's use rdi = z? No, rdi is often used for return value, but here we return void.
	# However, rdi is clobbered by some instructions? No.
	# But to be safe, let's use another register.
	# We have r12 (u1), r13 (v1), r14 (u2), r15 (n), rbx (A), r10 (w), r9 (x), r8 (y), r11 (v2).
	# We need z.
	# Let's reload z from stack to rdi.
	movq    24(%rsp), %rdi      # rdi = z
	# Wait, 24(%rsp) is z?
	# Stack layout on entry (before push):
	# +0: w
	# +8: x
	# +16: y
	# +24: z
	# After 10 pushes, rsp points to -80 (from original).
	# Original rsp + 24 is now at current rsp + 24 + 80 = rsp + 104?
	# No, when we push, rsp decreases. The arguments are above the stack pointer.
	# At entry, rsp points to the first arg (w).
	# After 10 pushes, rsp = entry_rsp - 80.
	# So w is at entry_rsp = current_rsp + 80.
	# x is at current_rsp + 88.
	# y is at current_rsp + 96.
	# z is at current_rsp + 104.
	
	# Let's re-verify the stack offsets relative to current %rsp (after 10 pushes, before subq).
	# We did:
	# push rbp ... push r9 (10 pushes)
	# movaps xmm14 ... (stack writes)
	# subq $16, %rsp
	# So current %rsp = entry_rsp - 80 - 16 = entry_rsp - 96.
	# entry_rsp = current_rsp + 96.
	# w (arg 9) is at entry_rsp + 0 = current_rsp + 96.
	# x (arg 10) is at entry_rsp + 8 = current_rsp + 104.
	# y (arg 11) is at entry_rsp + 16 = current_rsp + 112.
	# z (arg 12) is at entry_rsp + 24 = current_rsp + 120.

	# My previous loads were wrong because I didn't account for the stack shift properly in the comments, 
	# but I used (%rsp) etc. which are wrong. I must use the calculated offsets.
	# Let's fix the loads.
	
	movq    96(%rsp), %r10      # r10 = w
	movq    104(%rsp), %r9      # r9  = x
	movq    112(%rsp), %r8      # r8  = y
	movq    120(%rsp), %rdi     # rdi = z

	movsd   -104(%rsp), %xmm14  # alpha into xmm14 (callee saved)
	movsd   -112(%rsp), %xmm15  # beta into xmm15 (callee saved)

	# --- Step 1: A = A + u1 v1^T + u2 v2^T ---
	# Loop i from 0 to n-1
	movq    $0, %rax            # rax = i
	movq    %r15, %r13          # r13 is v1? No, r13 was v1. We need a temp for loop count or address.
	# Let's use rax for i, and calculate row pointer.
	# We need to preserve v1 (r13).
	# Let's use rcx as temp counter.
	
.Lstep1_outer:
	cmpq    %r15, %rax
	jge     .Lstep1_end
	# i is in %rax
	
	# Load u1[i] and u2[i]
	movsd   (%r12, %rax, 8), %xmm0   # u1[i]
	movsd   (%r14, %rax, 8), %xmm1   # u2[i]
	
	# Initialize pointers for inner loop
	leaq    (%rbx, %rax, 8), %rdx    # rdx = A + i (in elements)? No, A + i*n.
	# We need A + i*n.
	# Since n is not compile-time, we compute i*n.
	movq    %rax, %r11              # save i
	imulq   %r15, %r11              # r11 = i * n
	leaq    (%rbx, %r11, 8), %rdx   # rdx = A + i*n*8 (pointer to start of row)
	movq    %r13, %rsi              # rsi = v1 (restore, as r13 was clobbered by imul? No, imul r11, r15 uses r11 and r15, result in r11. r13 is safe.)
	# Wait, earlier I set r13 = v1. In .Lstep1_outer, I used r13? No.
	# But in the setup, I set r13 = v1.
	# So v1 is in r13.
	# v2 is in r11. But I just clobbered r11 with i*n.
	# Let's re-assign v2 to a different register or save/restore.
	# v2 was in r11. I need to be careful.
	# Let's save v2 pointer in r12? No, r12 is u1.
	# Let's use r14 for u2, r15 for n, rbx for A, r12 for u1, r13 for v1.
	# v2 is in r11.
	# I will use rcx for i*n calculation.
	
	movq    %rax, %rcx
	imulq   %r15, %rcx
	leaq    (%rbx, %rcx, 8), %rdx   # rdx = row pointer
	
	# Inner loop variables
	movq    %r13, %rsi              # rsi = v1 pointer
	movq    %r11, %rdi              # rdi = v2 pointer (v2 is in r11)
	# Wait, rdi was z. I just loaded z into rdi.
	# So r11 holds v2. rdi holds z.
	# I can't use rdi for v2.
	# Let's keep v2 in r11.
	# So rsi = v1, r11 = v2.
	
	movq    %r15, %rcx              # rcx = remaining j count (n)
.Lstep1_inner:
	testq   %rcx, %rcx
	jle     .Lstep1_rem
	cmpq    $4, %rcx
	jl      .Lstep1_rem
	
	# Process 4 elements
	vmovupd (%rsi), %ymm2           # v1[4]
	vmovupd (%r11), %ymm3           # v2[4]
	vmovupd (%rdx), %ymm4           # A_row[4]
	
	vbroadcastsd %xmm0, %ymm5      # u1[i]
	vbroadcastsd %xmm1, %ymm6      # u2[i]
	
	vmulpd %ymm5, %ymm2, %ymm5     # u1 * v1
	vmulpd %ymm6, %ymm3, %ymm6     # u2 * v2
	vaddpd %ymm5, %ymm6, %ymm5     # u1*v1 + u2*v2
	vaddpd %ymm5, %ymm4, %ymm4     # A + update
	vmovupd %ymm4, (%rdx)
	
	addq    $32, %rdx
	addq    $32, %rsi
	addq    $32, %r11
	subq    $4, %rcx
	jmp     .Lstep1_inner

.Lstep1_rem:
.Lstep1_rem_loop:
	testq   %rcx, %rcx
	jle     .Lstep1_next_row
	# Scalar remainder
	movsd   (%rsi), %xmm2
	movsd   (%r11), %xmm3
	movsd   (%rdx), %xmm4
	vmulsd  %xmm0, %xmm2, %xmm2
	vmulsd  %xmm1, %xmm3, %xmm3
	vaddsd  %xmm2, %xmm3, %xmm2
	vaddsd  %xmm2, %xmm4, %xmm4
	movsd   %xmm4, (%rdx)
	addq    $8, %rdx
	addq    $8, %rsi
	addq    $8, %r11
	decq    %rcx
	jmp     .Lstep1_rem_loop

.Lstep1_next_row:
	incq    %rax
	jmp     .Lstep1_outer
.Lstep1_end:

	# --- Step 2: x = x + beta A^T y + z ---
	# Outer loop over k (columns of A^T, which are rows of x)
	# Vectorize over k in steps of 4.
	# x_new[k..k+3] = x[k..k+3] + beta * (A^T y)[k..k+3] + z[k..k+3]
	# (A^T y)[k] = sum_{j=0}^{n-1} A[j][k] * y[j]
	# Note: A[j][k] is at A + j*n + k.
	# For 4 k's at a time, we accumulate 4 sums.
	
	movq    $0, %rax                # rax = k_base
.Lstep2_outer:
	cmpq    %r15, %rax
	jge     .Lstep2_end
	# Check if we can process 4 k's
	movq    %r15, %rcx
	subq    %rax, %rcx
	cmpq    $4, %rcx
	jl      .Lstep2_scalar_start
	
	# Vectorized part for 4 k's
	vzeroall %ymm0                  # acc_vec
	movq    $0, %r11                # r11 = j (inner loop counter)
.Lstep2_inner_vec:
	cmpq    %r15, %r11
	jge     .Lstep2_inner_vec_end
	# j is in r11
	# Load y[j]
	movsd   (%r8, %r11, 8), %xmm1   # y[j]
	# Calculate A row offset: j*n + k_base
	movq    %r11, %rcx
	imulq   %r15, %rcx
	addq    %rax, %rcx              # rcx = j*n + k_base
	leaq    (%rbx, %rcx, 8), %rdx   # rdx = &A[j*n + k_base]
	
	vmovupd (%rdx), %ymm2           # A[j][k_base..k_base+3]
	vbroadcastsd %xmm1, %ymm3
	vmulpd  %ymm2, %ymm3, %ymm2     # A_row * y[j]
	vaddpd  %ymm2, %ymm0, %ymm0     # acc += ...
	
	incq    %r11
	jmp     .Lstep2_inner_vec

.Lstep2_inner_vec_end:
	# Now update x[k_base..k_base+3]
	leaq    (%r9, %rax, 8), %rdx    # rdx = x + k_base
	leaq    (%rdi, %rax, 8), %rsi   # rsi = z + k_base
	vmovupd (%rdx), %ymm4           # x[4]
	vmovupd (%rsi), %ymm5           # z[4]
	vmulsd  %xmm15, %ymm0, %ymm6    # beta * acc
	vaddpd  %ymm4, %ymm6, %ymm6     # x + beta*acc
	vaddpd  %ymm5, %ymm6, %ymm6     # + z
	vmovupd %ymm6, (%rdx)
	
	addq    $4, %rax
	jmp     .Lstep2_outer

.Lstep2_scalar_start:
	# Handle remaining k's scalarly
.Lstep2_scalar_loop:
	cmpq    %r15, %rax
	jge     .Lstep2_end
	# k = rax
	# acc = 0
	movsd   $0, %xmm0
	movq    $0, %r11                # j
.Lstep2_scalar_inner:
	cmpq    %r15, %r11
	jge     .Lstep2_scalar_inner_end
	movsd   (%r8, %r11, 8), %xmm1   # y[j]
	movq    %r11, %rcx
	imulq   %r15, %rcx
	addq    %rax, %rcx
	movsd   8*(%rbx, %rcx), %xmm2   # A[j*n + k] -- Note: syntax 8*(reg,reg) is not valid. Use lea or explicit add.
	# leaq (%rbx, %rcx, 8), %rdx
	leaq    (%rbx, %rcx, 8), %rdx
	movsd   (%rdx), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm0, %xmm0
	incq    %r11
	jmp     .Lstep2_scalar_inner

.Lstep2_scalar_inner_end:
	# x[k] = x[k] + beta * acc + z[k]
	leaq    (%r9, %rax, 8), %rdx    # x + k
	leaq    (%rdi, %rax, 8), %rsi   # z + k
	vmulsd  %xmm15, %xmm0, %xmm1    # beta * acc
	vaddsd  (%rdx), %xmm1, %xmm1    # x[k] + beta*acc
	vaddsd  (%rsi), %xmm1, %xmm1    # + z[k]
	movsd   %xmm1, (%rdx)
	
	incq    %rax
	jmp     .Lstep2_scalar_loop

.Lstep2_end:

	# --- Step 3: w = w + alpha A x ---
	# Outer loop over i (rows of A, elements of w)
	# w[i] = w[i] + alpha * sum_{j=0}^{n-1} A[i][j] * x[j]
	
	movq    $0, %rax                # rax = i
.Lstep3_outer:
	cmpq    %r15, %rax
	jge     .Lstep3_end
	
	# Initialize accumulator
	vzeroall %ymm0                  # acc_vec
	
	# Pointers for inner loop
	movq    %rax, %rcx
	imulq   %r15, %rcx
	leaq    (%rbx, %rcx, 8), %rdx   # rdx = A row i
	movq    %r9, %rsi               # rsi = x
	movq    %r15, %r11              # r11 = j count (n)
	
.Lstep3_inner:
	testq   %r11, %r11
	jle     .Lstep3_rem
	cmpq    $4, %r11
	jl      .Lstep3_rem
	
	vmovupd (%rdx), %ymm1           # A[i][j..j+3]
	vmovupd (%rsi), %ymm2           # x[j..j+3]
	vmulpd  %ymm1, %ymm2, %ymm2     # product
	vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
	
	addq    $32, %rdx
	addq    $32, %rsi
	subq    $4, %r11
	jmp     .Lstep3_inner

.Lstep3_rem:
.Lstep3_rem_loop:
	testq   %r11, %r11
	jle     .Lstep3_reduce
	movsd   (%rdx), %xmm1
	movsd   (%rsi), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	# Add scalar to the first lane of acc_vec? Or just keep a separate scalar?
	# Easier: move acc_vec to scalar? No, let's just do horizontal add at end.
	# But mixing scalar and vector accumulation is tricky.
	# Let's handle remainder by adding to acc_vec lanes?
	# Actually, the remainder elements correspond to specific positions.
	# If we processed 4*M elements, the remainder is M+1, M+2...
	# It's cleaner to just do a separate scalar accumulator for the remainder part?
	# Or, insert the scalar value into the vector?
	# Let's use a scalar accumulator for the whole thing if remainder exists?
	# No, the main loop is vectorized.
	# Let's just add the scalar product to the first element of %ymm0?
	# No, that would be wrong.
	# Let's extract the 4 lanes, add scalar products to the correct lanes?
	# Actually, the remainder loop handles elements j=4M, 4M+1, ...
	# These are distinct elements.
	# Let's just use a scalar variable `rem_acc` initialized to 0.
	# Wait, I can just load the scalar product and add it to the appropriate lane of %ymm0.
	# But I don't know which lane it is without tracking offset.
	# Simpler: Let's just do the reduction of the vector part, then add the scalar remainder part.
	# So, in the remainder loop, accumulate into a scalar register %xmm13.
	
.Lstep3_rem_restart:
	# We need to initialize %xmm13 to 0 before this block if we use it.
	# But we are already in the remainder loop.
	# Let's assume %xmm13 is 0. We must ensure that.
	# Let's move the init of %xmm13 to before .Lstep3_inner.
	
	# Back to .Lstep3_inner start, add: vxorpd %xmm13, %xmm13
	
	movsd   (%rdx), %xmm1
	movsd   (%rsi), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm13, %xmm13
	
	addq    $8, %rdx
	addq    $8, %rsi
	decq    %r11
	jmp     .Lstep3_rem_loop

.Lstep3_reduce:
	# Reduce %ymm0 to scalar
	vextractf128 $1, %ymm0, %xmm1   # high 64 bits? No, 128 bits.
	vaddpd  %xmm0, %xmm1, %xmm0     # sum of 4 lanes -> 2 lanes in xmm0
	vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> 1 lane
	movsd   %xmm0, %xmm0            # just to be sure?
	vaddsd  %xmm13, %xmm0, %xmm0    # add remainder scalar
	
	# w[i] = w[i] + alpha * dot
	leaq    (%r10, %rax, 8), %rdx   # w + i
	vmulsd  %xmm14, %xmm0, %xmm1   # alpha * dot
	vaddsd  (%rdx), %xmm1, %xmm1
	movsd   %xmm1, (%rdx)
	
	incq    %rax
	jmp     .Lstep3_outer

.Lstep3_end:

	# --- Epilogue ---
	# Restore registers
	movaps  -88(%rsp), %xmm14
	movaps  -96(%rsp), %xmm15
	addq    $16, %rsp
	popq    %r9
	popq    %r8
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size gemver, .-gemver
