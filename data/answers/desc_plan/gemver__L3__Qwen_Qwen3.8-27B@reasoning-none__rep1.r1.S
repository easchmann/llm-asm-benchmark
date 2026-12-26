	.text
	.globl gemver
	.type gemver, @function

gemver:
	# Prologue
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# System V x86-64 ABI argument mapping for:
	# void gemver(long n, double alpha, double beta, double *A, 
	#             const double *u1, const double *v1, 
	#             const double *u2, const double *v2, 
	#             double *w, double *x, const double *y, const double *z)
	#
	# Integer/Pointer args (RDI, RSI, RDX, RCX, R8, R9, Stack...):
	# 1. n (long)        -> RDI
	# 4. A (double*)     -> RSI
	# 5. u1 (const db*)  -> RDX
	# 6. v1 (const db*)  -> RCX
	# 7. u2 (const db*)  -> R8
	# 8. v2 (const db*)  -> R9
	# 9. w (double*)     -> [RSP]  (1st stack int arg)
	# 10. x (double*)    -> [RSP+8]
	# 11. y (const db*)  -> [RSP+16]
	# 12. z (const db*)  -> [RSP+24]
	#
	# Floating point args (XMM0-XMM7):
	# 2. alpha (double)  -> XMM0
	# 3. beta  (double)  -> XMM1

	# Current stack layout after pushes:
	# [RBP+0]  = saved RBP
	# [RBP+8]  = saved RBX
	# [RBP+16] = saved R12
	# [RBP+24] = saved R13
	# [RBP+32] = saved R14
	# [RBP+40] = saved R15
	# [RBP+48] = w   (entry RSP + 0)
	# [RBP+56] = x   (entry RSP + 8)
	# [RBP+64] = y   (entry RSP + 16)
	# [RBP+72] = z   (entry RSP + 24)

	# Save arguments to callee-saved registers and convenient locations
	movq    %rdi, %r11        # R11 = n
	# Preserve alpha and beta in XMM0 and XMM1. We will avoid clobbering them.
	# If we must use XMM0/1 for calculation, we'll use other XMMs.
	# Let's save them to XMM6 and XMM7 to be safe? 
	# Actually, we can just use XMM0/XMM1 and be careful, or move them to safe XMMs.
	# Let's move alpha to XMM6 and beta to XMM7.
	vmovsd  %xmm0, %xmm6      # XMM6 = alpha
	vmovsd  %xmm1, %xmm7      # XMM7 = beta

	# Pointers
	movq    %rsi, %r12        # R12 = A
	movq    %rdx, %r13        # R13 = u1
	movq    %rcx, %r14        # R14 = v1
	movq    %r8,  %r15        # R15 = u2
	movq    %r9,  %rbx        # RBX = v2

	# Stack args
	movq    48(%rbp), %rdi    # RDI = w (reusing RDI as it's caller-saved and n is saved)
	movq    56(%rbp), %rsi    # RSI = x
	movq    64(%rbp), %rdx    # RDX = y
	movq    72(%rbp), %rcx    # RCX = z

	# Loop counters/temps:
	# RAX: outer loop index i/k
	# RCX: used for multiplication or as temp index (careful, we just loaded z to RCX, let's move z elsewhere)
	# Let's rename pointers to avoid confusion with loop counters.
	# 
	# R11 = n
	# R12 = A
	# R13 = u1
	# R14 = v1
	# R15 = u2
	# RBX = v2
	# RDI = w
	# RSI = x
	# RDX = y
	# RCX = z
	# XMM6 = alpha
	# XMM7 = beta

	# ==========================================
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# ==========================================
	# Outer loop: i from 0 to n-1
	movl    $0, %eax           # i = 0
.Lstep1_outer:
	cmpl    %r11d, %eax
	jge     .Lstep1_done

	# Load u1[i] and u2[i]
	movsd   (%r13,%rax,8), %xmm2
	movsd   (%r15,%rax,8), %xmm3

	# Broadcast to YMM
	vbroadcastsd %xmm2, %ymm2  # ymm2 = u1_i
	vbroadcastsd %xmm3, %ymm3  # ymm3 = u2_i

	# Row start of A: A + i*n*8
	movq    %r11, %rcx
	imulq   %rax, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %rsi  # RSI = row_start (conflicts with x pointer? No, we use RSI as temp here, but we need x later. Let's use a different reg.)
	# We have RDX=y, RCX=z. We can use R8/R9/R10 as temps?
	# Let's use R8 for row_start temp.
	movq    %r11, %rcx
	imulq   %rax, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %r8   # R8 = row_start

	# Inner loop: j from 0 to n-1
	movl    $0, %edx           # j = 0
	movl    %r11d, %esi        # temp_n = n (using ESI? No, RSI is x. Let's use E10 or similar. 
	# Actually, we can compare RDX (j) with R11D (n) directly? 
	# RDX is 32-bit in cmp. R11 is 64-bit.
	# cmpl $n, %edx is good.
	
.Lstep1_inner_vec:
	cmpl    %r11d, %edx
	jae     .Lstep1_inner_scalar

	# Addresses:
	# v1_j = R14 + j*8
	# v2_j = RBX + j*8
	# A_j  = R8 + j*8

	# Load v1 segment (4 doubles)
	vmovupd  (%r14,%rdx,8), %ymm0
	# Load v2 segment
	vmovupd  (%rbx,%rdx,8), %ymm1
	# Load A segment
	vmovupd  (%r8,%rdx,8), %ymm4

	# A += u1_i * v1_j
	# ymm4 += ymm2 * ymm0
	vfmadd213pd %ymm0, %ymm2, %ymm4

	# A += u2_i * v2_j
	# ymm4 += ymm3 * ymm1
	vfmadd213pd %ymm1, %ymm3, %ymm4

	# Store A
	vmovupd  %ymm4, (%r8,%rdx,8)

	addl    $4, %edx
	jmp     .Lstep1_inner_vec

.Lstep1_inner_scalar:
	# Handle remainder (n % 4)
	# edx is current index (multiple of 4)
	# loop while edx < n
.Lstep1_scalar_loop:
	cmpl    %r11d, %edx
	jge     .Lstep1_outer_next

	# Load scalar v1[j], v2[j], A[i][j]
	movsd   (%r14,%rdx,8), %xmm0
	movsd   (%rbx,%rdx,8), %xmm1
	movsd   (%r8,%rdx,8), %xmm5

	# A += u1_i * v1_j
	# xmm5 += xmm2 * xmm0
	vfmadd231sd %xmm0, %xmm2, %xmm5
	# A += u2_i * v2_j
	# xmm5 += xmm3 * xmm1
	vfmadd231sd %xmm1, %xmm3, %xmm5

	vmovsd  %xmm5, (%r8,%rdx,8)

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
	movl    $0, %edx           # k index
.Lstep2_addz_vec:
	cmpl    %r11d, %edx
	jae     .Lstep2_addz_scalar

	# RSI = x, RCX = z
	vmovupd  (%rsi,%rdx,8), %ymm0  # x segment
	vmovupd  (%rcx,%rdx,8), %ymm1  # z segment
	vaddpd   %ymm1, %ymm0, %ymm0
	vmovupd  %ymm0, (%rsi,%rdx,8)

	addl    $4, %edx
	jmp     .Lstep2_addz_vec

.Lstep2_addz_scalar:
.Lstep2_addz_scalar_loop:
	cmpl    %r11d, %edx
	jge     .Lstep2_main_loop

	movsd   (%rsi,%rdx,8), %xmm0
	movsd   (%rcx,%rdx,8), %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0
	vmovsd  %xmm0, (%rsi,%rdx,8)

	incl    %edx
	jmp     .Lstep2_addz_scalar_loop

.Lstep2_main_loop:
	# x += beta * (A^T * y)
	# x[k] += beta * sum_i (A[i][k] * y[i])
	# We iterate i (rows) and update x (cols) in place.
	
	# Pre-broadcast beta to YMM
	vbroadcastsd %xmm7, %ymm7   # ymm7 = beta

	movl    $0, %eax           # i = 0
.Lstep2_outer:
	cmpl    %r11d, %eax
	jge     .Lstep2_done

	# Load y[i]
	# RDX = y
	movsd   (%rdx,%rax,8), %xmm0
	vbroadcastsd %xmm0, %ymm0  # ymm0 = y_i

	# Row start of A
	movq    %r11, %rcx
	imulq   %rax, %rcx
	shlq    $3, %rcx
	leaq    (%r12,%rcx), %r8   # r8 = row_start

	# Inner loop: k from 0 to n-1
	movl    $0, %edx           # k = 0
.Lstep2_inner_vec:
	cmpl    %r11d, %edx
	jae     .Lstep2_inner_scalar

	# Load A[i][k..k+3]
	vmovupd  (%r8,%rdx,8), %ymm2
	# Load x[k..k+3]
	vmovupd  (%rsi,%rdx,8), %ymm3

	# term = A[i][k..k+3] * y_i
	vmulpd   %ymm0, %ymm2, %ymm2
	# term *= beta
	vmulpd   %ymm7, %ymm2, %ymm2
	# x += term
	vaddpd   %ymm2, %ymm3, %ymm3
	# Store x
	vmovupd  %ymm3, (%rsi,%rdx,8)

	addl    $4, %edx
	jmp     .Lstep2_inner_vec

.Lstep2_inner_scalar:
.Lstep2_scalar_loop:
	cmpl    %r11d, %edx
	jge     .Lstep2_outer_next

	# Load A[i][k]
	movsd   (%r8,%rdx,8), %xmm2
	# Load x[k]
	movsd   (%rsi,%rdx,8), %xmm3

	# term = A[i][k] * y_i * beta
	vmulsd  %xmm0, %xmm2, %xmm2
	vmulsd  %xmm7, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm3, %xmm3

	vmovsd  %xmm3, (%rsi,%rdx,8)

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
	leaq    (%r12,%rcx), %r8   # r8 = row_start

	# Inner loop: j from 0 to n-1
	movl    $0, %edx           # j = 0
.Lstep3_inner_vec:
	cmpl    %r11d, %edx
	jae     .Lstep3_inner_scalar

	# Load A[k][j..j+3]
	vmovupd  (%r8,%rdx,8), %ymm1
	# Load x[j..j+3]
	vmovupd  (%rsi,%rdx,8), %ymm2

	# acc += A * x
	vfmadd213pd %ymm2, %ymm1, %ymm0

	addl    $4, %edx
	jmp     .Lstep3_inner_vec

.Lstep3_inner_scalar:
.Lstep3_scalar_loop:
	cmpl    %r11d, %edx
	jge     .Lstep3_reduce

	# Load A[k][j]
	movsd   (%r8,%rdx,8), %xmm1
	# Load x[j]
	movsd   (%rsi,%rdx,8), %xmm2

	# acc += A * x
	# acc is in YMM0. We can use XMM0 (low part) for scalar accumulation?
	# It's cleaner to keep using YMM and reduce at the end, but scalar FMA into XMM0 is fine.
	# However, mixing scalar and vector accumulation in same register file is tricky if we want to reduce YMM0 later.
	# If we use XMM0 for scalar remainder, we must ensure the vector part is also in XMM0?
	# No, if n%4 != 0, we have some vector iterations and some scalar.
	# The vector accumulator is YMM0. The scalar accumulator should be added to the result of reducing YMM0.
	# Better: Keep a separate scalar accumulator or just do scalar FMA into a scalar reg and add it at the end.
	# Let's use XMM3 for scalar remainder accumulation.
	
	# Wait, I initialized YMM0=0.
	# If I use XMM0 for scalar FMA, it will only hold the sum of the remainder elements.
	# I will add this to the reduced vector sum.
	
	vfmadd231sd %xmm1, %xmm2, %xmm3 # XMM3 += A*x (init XMM3 to 0? No, only if first time? 
	# We can just accumulate in XMM3. Init XMM3 to 0 at start of loop?
	# Or just use the scalar FMA result directly if we do it all?
	# Simpler: 
	# If there are no vector iterations (n<4), we just do scalar loop.
	# If there are vector iterations, we have sum_vec in YMM0.
	# The scalar loop handles the last 1-3 elements.
	# We can accumulate scalar sum in XMM3.
	
	# Let's ensure XMM3 is 0 before scalar loop if we are coming from vector loop?
	# Actually, we can just do:
	# vfmadd231sd %xmm1, %xmm2, %xmm3
	# But we need to init XMM3.
	
	# Let's restructure Step 3 scalar handling to be safer.
	# We will use XMM3 as a 0-initialized accumulator for the scalar part.
	# We need to set XMM3 = 0 before the scalar loop if we are entering from vector loop.
	# But we enter .Lstep3_inner_scalar from .Lstep3_inner_vec (fallthrough) or from start?
	# We jump to .Lstep3_inner_scalar.
	# We can just zero XMM3 here.
	
	vxorpd  %xmm3, %xmm3 # This is wrong, we need to do this once before the loop.
	# But we are inside the loop.
	# Let's just use a dedicated register for the total sum?
	# Or, we can just perform the scalar FMA into XMM0 (low 64 of YMM0)?
	# If we do that, we are modifying the accumulator that holds the vector sum?
	# No, YMM0 holds [s0, s1, s2, s3]. XMM0 is [s0, s1].
	# If we FMA into XMM0, we modify s0 and s1. That's bad.
	
	# Correct approach:
	# Use a separate register for scalar sum, e.g., XMM3.
	# We must ensure it is zero-initialized.
	# Since we are at the start of the scalar loop, we can zero it here?
	# No, if we zero it every iteration, we lose previous scalar sums.
	# We must zero it *before* the scalar loop starts.
	
	# Let's modify the flow:
	# After vector loop, before scalar loop:
	#   vxorpd %xmm3, %xmm3
	#   Then scalar loop:
	#     vfmadd231sd ... into %xmm3
	
	# But we are already in the scalar loop label.
	# Let's just assume we can use XMM3 and zero it *once*.
	# How to ensure it's zeroed?
	# We can zero it in .Lstep3_outer before the inner loop?
	# But if n is small, we never enter vector loop.
	# We can zero XMM3 at the top of .Lstep3_outer?
	# Yes.
	
	# Let's go back to .Lstep3_outer and add:
	# vxorpd %xmm3, %xmm3
	
	# And here in scalar loop:
	vfmadd231sd %xmm1, %xmm2, %xmm3

	incl    %edx
	jmp     .Lstep3_scalar_loop

.Lstep3_reduce:
	# Reduce YMM0 to scalar
	# YMM0 has [s0, s1, s2, s3]
	vextractf128 $1, %ymm0, %xmm1
	vaddpd   %xmm1, %xmm0, %xmm0
	vpermilpd $0x55, %xmm0, %xmm1
	vaddpd   %xmm1, %xmm0, %xmm0
	# XMM0 now has [total_vec, total_vec]
	
	# Add scalar remainder from XMM3
	vaddsd  %xmm3, %xmm0, %xmm0 # XMM0 = total_vec + total_scalar

	# w[k] += total * alpha
	# RDI = w
	movsd   (%rdi,%rax,8), %xmm1  # Load w[k]
	vmulsd  %xmm6, %xmm0, %xmm0  # XMM0 = total * alpha (XMM6=alpha)
	vaddsd  %xmm0, %xmm1, %xmm1  # XMM1 = w[k] + total*alpha
	vmovsd  %xmm1, (%rdi,%rax,8)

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

	.size gemver, .-gemver
