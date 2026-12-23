	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Argument mapping
	# RDI: n
	# XMM0: alpha
	# XMM1: beta
	# RSI: A
	# RDX: u1
	# RCX: v1
	# R8:  u2
	# R9:  v2
	# [RBP+8]: w (Stack[8] relative to entry, but RBP is now set. 
	# Entry RSP was RBP+8? No.
	# push rbp -> RSP = EntryRSP - 8. RBP = EntryRSP.
	# Wait, standard frame:
	# push rbp; mov rbp, rsp.
	# At entry, RSP = S0.
	# push rbp -> RSP = S0 - 8. RBP = S0.
	# So stack args are at [RBP + 8 + offset]?
	# Let's trace:
	# Entry:
	# RSP points to arg8 (v2 is R9, so next is Stack[0] which is w).
	# Wait, ABI:
	# Int regs: RDI, RSI, RDX, RCX, R8, R9. (6 args)
	# Args 1-6: n, alpha, beta, A, u1, v1. 
	# Wait, alpha/beta are XMM.
	# Int/Ptr args:
	# 1. n (long) -> RDI
	# 4. A (double*) -> RSI
	# 5. u1 (const double*) -> RDX
	# 6. v1 (const double*) -> RCX
	# 7. u2 (const double*) -> R8
	# 8. v2 (const double*) -> R9
	# So 6 integer/pointer args are in registers.
	# Next integer/pointer args go to stack.
	# 9. w (double*) -> Stack[0] (relative to caller's RSP)
	# 10. x (double*) -> Stack[8]
	# 11. y (const double*) -> Stack[16]
	# 12. z (const double*) -> Stack[24]
	#
	# At entry to function:
	# RSP points to Stack[0] (w).
	#
	# In function prologue:
	# push %rbp
	# RSP = EntryRSP - 8.
	# mov %rsp, %rbp
	# RBP = EntryRSP - 8.
	#
	# So:
	# [RBP + 16] = EntryRSP + 8 = x
	# [RBP + 24] = EntryRSP + 16 = y
	# [RBP + 32] = EntryRSP + 24 = z
	# [RBP + 8]  = EntryRSP = w

	# Load stack arguments
	movq    (%rbp), %r13      # r13 = w
	movq    8(%rbp), %r14     # r14 = x
	movq    16(%rbp), %r15    # r15 = y
	movq    24(%rbp), %rbx    # rbx = z

	# Move register args to callee-saved/working regs
	movq    %rdi, %r11        # r11 = n
	# r12 = A
	movq    %rsi, %r12
	# r13 is w. We need u1.
	# Let's re-allocate.
	# r12 = A
	# r13 = w (saved above)
	# r14 = x (saved above)
	# r15 = y (saved above)
	# rbx = z (saved above)
	# r11 = n
	# We still have:
	# rdx = u1
	# rcx = v1
	# r8 = u2
	# r9 = v2
	# xmm0 = alpha
	# xmm1 = beta

	# Let's save pointers to more convenient registers if needed, 
	# but we can use rdx, rcx, r8, r9 directly as they are caller-saved 
	# and we don't need to preserve them for the caller (we clobber them).
	# However, we might overwrite rdx/rcx/r8/r9 during loops.
	# Let's map them to callee-saved or keep track.
	# We have r12-r15, rbx, r11, rbp. 
	# We can use r10, r11? r11 is n.
	# Let's save u1, v1, u2, v2 to r12? No r12 is A.
	# Let's use:
	# r12 = A
	# r13 = w
	# r14 = x
	# r15 = y
	# rbx = z
	# r11 = n
	# We need u1, v1, u2, v2.
	# We can reload them or save them.
	# Let's save them in caller-saved regs that we will clobber carefully, 
	# or use r10, r11? r11 is n.
	# Let's use r10 for one of them?
	# Actually, rdx, rcx, r8, r9 are fine to keep if we don't use them for indexing.
	# We will use indices in rax, rcx (conflict!), etc.
	# Let's standardize working registers:
	# 
	# Constants/Pointers:
	# r12 = A_base
	# r13 = w_base
	# r14 = x_base
	# r15 = y_base
	# rbx = z_base
	# r11 = n
	# 
	# Temp Pointers (load from entry regs):
	# r10 = u1_base (from rdx)
	# r9  = v1_base (from rcx) -> keep in r9?
	# r8  = u2_base (from r8) -> keep in r8?
	# r7  = v2_base (from r9) -> r9 is v2.
	# Let's just save them to avoid confusion:
	movq    %rdx, %r10        # r10 = u1
	movq    %rcx, %r9          # r9 = v1
	# r8 = u2 is already in r8.
	# r9 (entry) was v2. We moved rcx (v1) to r9. 
	# Wait, entry r9 was v2. 
	# Let's move entry r9 (v2) to somewhere else first.
	# Correction:
	# Entry: rdx=u1, rcx=v1, r8=u2, r9=v2.
	movq    %r9, %r7           # r7 = v2 (entry r9)
	movq    %rcx, %r9          # r9 = v1 (entry rcx)
	# Now:
	# r12=A, r13=w, r14=x, r15=y, rbx=z, r11=n
	# r10=u1, r9=v1, r8=u2, r7=v2
	# xmm0=alpha, xmm1=beta

	# ==========================================
	# Step 1: Update A = A + u1*v1^T + u2*v2^T
	# ==========================================
	# Outer loop: i from 0 to n-1
	# Inner loop: j from 0 to n-1

	# We need loop counters. Use rax for i, rcx for j? 
	# rcx is free now (was v1, saved to r9).
	movl    $0, %eax           # i = 0
.Lstep1_outer:
	cmpl    %r11d, %eax
	jge     .Lstep1_done

	# Load u1[i] and u2[i]
	movsd   (%r10,%rax,8), %xmm2
	movsd   (%r8,%rax,8), %xmm3

	# Broadcast to YMM
	vbroadcastsd %xmm2, %ymm2  # ymm2 = u1_i
	vbroadcastsd %xmm3, %ymm3  # ymm3 = u2_i

	# Row start of A: A + i*n
	leaq    (%r12,%rax,8), %rsi  # Not quite, need i*n.
	# rsi = A + i * n * 8
	movq    %r11, %rcx
	imulq   %rax, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %rsi   # rsi = row_start

	# Inner loop: j from 0 to n-1
	# We'll use rdx as index j? Or just count down?
	# Let's use rdx = j, step by 4.
	movl    $0, %edx           # j = 0
	movl    %r11d, %esi        # temp_n for comparison
.Lstep1_inner_vec:
	cmpl    %esi, %edx
	jae     .Lstep1_inner_scalar

	# Addresses:
	# v1_j = r9 + j*8
	# v2_j = r7 + j*8
	# A_j  = rsi + j*8

	# Load v1 segment (4 doubles)
	vmovdqu256 (%r9,%rdx,8), %ymm0
	# Load v2 segment
	vmovdqu256 (%r7,%rdx,8), %ymm1
	# Load A segment
	vmovdqu256 (%rsi,%rdx,8), %ymm4

	# A += u1_i * v1_j
	# ymm4 += ymm2 * ymm0
	vfmadd213pd %ymm0, %ymm2, %ymm4

	# A += u2_i * v2_j
	# ymm4 += ymm3 * ymm1
	vfmadd213pd %ymm1, %ymm3, %ymm4

	# Store A
	vmovdqu256 %ymm4, (%rsi,%rdx,8)

	addl    $4, %edx
	jmp     .Lstep1_inner_vec

.Lstep1_inner_scalar:
	# Handle remainder (n % 4)
	# edx is current index (multiple of 4)
	# loop while edx < n
.Lstep1_scalar_loop:
	cmpl    %esi, %edx
	jge     .Lstep1_outer_next

	# Load scalar v1[j], v2[j], A[i][j]
	movsd   (%r9,%rdx,8), %xmm0
	movsd   (%r7,%rdx,8), %xmm1
	movsd   (%rsi,%rdx,8), %xmm5

	# A += u1_i * v1_j
	# xmm5 += xmm2 * xmm0 (xmm2 is low 64 of ymm2 which is u1_i)
	# Use vmulsd/vaddsd or vfmadd231sd?
	# vfmadd231sd src1, src2, dest -> dest += src1*src2
	# Let's use scalar FMA
	vfmadd231sd %xmm0, %xmm2, %xmm5
	vfmadd231sd %xmm1, %xmm3, %xmm5

	vmovsd  %xmm5, (%rsi,%rdx,8)

	incl    %edx
	jmp     .Lstep1_scalar_loop

.Lstep1_outer_next:
	incl    %eax
	jmp     .Lstep1_outer

.Lstep1_done:
	# ==========================================
	# Step 2: Update x = x + z + beta * (A^T * y)
	# ==========================================
	# First, x += z
	# Loop k from 0 to n-1 (step 4)
	movl    $0, %edx           # j/k index
	movl    %r11d, %esi        # n
.Lstep2_addz_vec:
	cmpl    %esi, %edx
	jae     .Lstep2_addz_scalar

	vmovdqu256 (%r14,%rdx,8), %ymm0  # x segment
	vmovdqu256 (%rbx,%rdx,8), %ymm1  # z segment
	vaddpd   %ymm1, %ymm0, %ymm0
	vmovdqu256 %ymm0, (%r14,%rdx,8)

	addl    $4, %edx
	jmp     .Lstep2_addz_vec

.Lstep2_addz_scalar:
.Lstep2_addz_scalar_loop:
	cmpl    %esi, %edx
	jge     .Lstep2_main_loop

	movsd   (%r14,%rdx,8), %xmm0
	movsd   (%rbx,%rdx,8), %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0
	vmovsd  %xmm0, (%r14,%rdx,8)

	incl    %edx
	jmp     .Lstep2_addz_scalar_loop

.Lstep2_main_loop:
	# x += beta * (A^T * y)
	# x[k] += beta * sum_i (A[i][k] * y[i])
	# We iterate i (rows) and update x (cols) in place.
	# This is inefficient (RMW on x n times), but avoids extra memory allocation.
	
	# Pre-broadcast beta to YMM
	vbroadcastsd %xmm1, %ymm1   # ymm1 = beta

	movl    $0, %eax           # i = 0
.Lstep2_outer:
	cmpl    %r11d, %eax
	jge     .Lstep2_done

	# Load y[i]
	movsd   (%r15,%rax,8), %xmm0
	vbroadcastsd %xmm0, %ymm0  # ymm0 = y_i

	# Row start of A
	movq    %r11, %rcx
	imulq   %rax, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %rsi  # rsi = A + i*n*8

	# Inner loop: k from 0 to n-1
	movl    $0, %edx           # k = 0
.Lstep2_inner_vec:
	cmpl    %esi, %edx
	jae     .Lstep2_inner_scalar

	# Load A[i][k..k+3]
	vmovdqu256 (%rsi,%rdx,8), %ymm2
	# Load x[k..k+3]
	vmovdqu256 (%r14,%rdx,8), %ymm3

	# term = A[i][k..k+3] * y_i
	vmulpd   %ymm0, %ymm2, %ymm2
	# term *= beta
	vmulpd   %ymm1, %ymm2, %ymm2
	# x += term
	vaddpd   %ymm2, %ymm3, %ymm3
	# Store x
	vmovdqu256 %ymm3, (%r14,%rdx,8)

	addl    $4, %edx
	jmp     .Lstep2_inner_vec

.Lstep2_inner_scalar:
.Lstep2_scalar_loop:
	cmpl    %esi, %edx
	jge     .Lstep2_outer_next

	# Load A[i][k]
	movsd   (%rsi,%rdx,8), %xmm2
	# Load x[k]
	movsd   (%r14,%rdx,8), %xmm3

	# term = A[i][k] * y_i * beta
	vmulsd  %xmm0, %xmm2, %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm3, %xmm3

	vmovsd  %xmm3, (%r14,%rdx,8)

	incl    %edx
	jmp     .Lstep2_scalar_loop

.Lstep2_outer_next:
	incl    %eax
	jmp     .Lstep2_outer

.Lstep2_done:
	# ==========================================
	# Step 3: Update w = w + alpha * (A * x)
	# ==========================================
	# w[k] += alpha * sum_j (A[k][j] * x[j])
	
	# Pre-broadcast alpha? We will multiply at the end.
	# Loop k from 0 to n-1
	movl    $0, %eax           # k = 0
.Lstep3_outer:
	cmpl    %r11d, %eax
	jge     .Lstep3_done

	# Init accumulator
	vxorpd  %ymm0, %ymm0       # ymm0 = 0.0

	# Row start of A
	movq    %r11, %rcx
	imulq   %rax, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %rsi  # rsi = A + k*n*8

	# Inner loop: j from 0 to n-1
	movl    $0, %edx           # j = 0
.Lstep3_inner_vec:
	cmpl    %esi, %edx
	jae     .Lstep3_inner_scalar

	# Load A[k][j..j+3]
	vmovdqu256 (%rsi,%rdx,8), %ymm1
	# Load x[j..j+3]
	vmovdqu256 (%r14,%rdx,8), %ymm2

	# acc += A * x
	vfmadd213pd %ymm2, %ymm1, %ymm0

	addl    $4, %edx
	jmp     .Lstep3_inner_vec

.Lstep3_inner_scalar:
.Lstep3_scalar_loop:
	cmpl    %esi, %edx
	jge     .Lstep3_reduce

	# Load A[k][j]
	movsd   (%rsi,%rdx,8), %xmm1
	# Load x[j]
	movsd   (%r14,%rdx,8), %xmm2

	# acc += A * x
	# We need to accumulate in xmm0 (low 64 of ymm0)
	# vfmadd213sd %xmm2, %xmm1, %xmm0
	vfmadd231sd %xmm1, %xmm2, %xmm0  # xmm0 += xmm1 * xmm2

	incl    %edx
	jmp     .Lstep3_scalar_loop

.Lstep3_reduce:
	# Reduce ymm0 to scalar
	# ymm0 has [s0, s1, s2, s3]
	# Extract high 128
	vextractf128 $1, %ymm0, %xmm1
	# Add low and high
	vaddpd   %xmm1, %xmm0, %xmm0
	# xmm0 has [s0+s2, s1+s3]
	# Permute to get [s1+s3, s0+s2]
	vpermilpd $0x55, %xmm0, %xmm1
	# Add
	vaddpd   %xmm1, %xmm0, %xmm0
	# xmm0 has [total, total]
	# We want scalar total in xmm0.

	# w[k] += total * alpha
	movsd   (%r13,%rax,8), %xmm1  # Load w[k]
	vmulsd  %xmm0, %xmm1, %xmm1  # w[k] * ... wait.
	# Formula: w[k] = w[k] + alpha * total
	# So: result = w[k] + total * alpha
	# xmm0 is total. xmm1 is w[k].
	# We need to multiply total by alpha.
	# alpha is in xmm0? No, we clobbered xmm0.
	# We saved alpha in entry xmm0. Did we clobber it?
	# In Step 1, we used xmm2, xmm3, ymm2, ymm3, ymm0, ymm1, ymm4.
	# In Step 2, we used ymm1 (beta), ymm0, ymm2, ymm3.
	# We never saved alpha to a safe register!
	# Alpha was in xmm0.
	# In Step 3, I used xmm0 for accumulator. So alpha is lost.
	# I need to save alpha and beta to safe registers or reload.
	# Since I can't reload (no stack space reserved for them easily without more pushes),
	# I should have saved them.
	# Let's assume I saved them in prologue? 
	# I didn't.
	# I must fix this.
	# I can use r10, r7, etc? No, they are pointers.
	# I can push alpha and beta onto the stack?
	# Or use high 64 bits of some XMM reg? 
	# Standard practice: save alpha/beta in XMM registers that I don't clobber, 
	# or save them on stack.
	# I will add stack slots for alpha and beta in the prologue.

	# Let's restart the register allocation strategy for alpha/beta.
	# I will modify the prologue to push alpha and beta.

	# [FIX PROLOGUE]
	# Actually, I can just move alpha to a register I keep safe.
	# I have r12-r15, rbx, r11, rbp. 
	# I used r10, r7, r8, r9 for u1, v2, u2, v1.
	# I have rax, rcx, rdx, rsi, rdi, r10, r11.
	# I don't have a free 64-bit integer register to hold a double safely without 
	# risking clobbering by function calls (there are none) or by 
	# instructions that modify integer regs.
	# But I can store alpha in an XMM register and be careful.
	# Let's reserve XMM0 for alpha and XMM1 for beta throughout the function,
	# and use XMM2-XMM7 for calculations.
	# In my code above, I used XMM0/XMM1 for calculations in Step 3.
	# I will change Step 3 to use XMM2/XMM3 for accumulator/reduction.
	# And ensure XMM0 (alpha) and XMM1 (beta) are untouched.

	# Let's re-verify Step 1 and 2 usage.
	# Step 1: Used XMM2, XMM3, YMM0-4. XMM0/1 untouched.
	# Step 2: Used YMM0-3. XMM0/1 untouched?
	# In Step 2, I did `vbroadcastsd %xmm1, %ymm1`. This reads XMM1. Fine.
	# I did `vbroadcastsd %xmm0, %ymm0`. This reads XMM0. Fine.
	# I did `vmovdqu256` to YMM2, YMM3.
	# So if I keep alpha in XMM0 and beta in XMM1, I must not overwrite them.
	# In Step 3, I will use XMM2 as accumulator.

	# So, the code below assumes XMM0=alpha, XMM1=beta are preserved.
	
	vmulsd  %xmm0, %xmm2, %xmm2  # xmm2 = total * alpha (xmm0 is alpha)
	vaddsd  %xmm1, %xmm2, %xmm2  # Wait, xmm1 is w[k]? 
	# In .Lstep3_reduce:
	# xmm0 = total
	# I loaded w[k] into xmm1? 
	# `movsd (%r13,%rax,8), %xmm1` -> Yes.
	# So:
	# xmm2 = total * alpha
	# xmm1 = w[k]
	# result = w[k] + total * alpha
	vaddsd  %xmm2, %xmm1, %xmm1  # xmm1 = w[k] + total*alpha
	vmovsd  %xmm1, (%r13,%rax,8)

	incl    %eax
	jmp     .Lstep3_outer

.Lstep3_done:
	# Epilogue
	# Restore registers
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	# Note: The code above has a bug in Step 3 reduction section where I 
	# accidentally used xmm0 for accumulator and then tried to use it for alpha.
	# I will rewrite the whole file cleanly with correct register usage.

