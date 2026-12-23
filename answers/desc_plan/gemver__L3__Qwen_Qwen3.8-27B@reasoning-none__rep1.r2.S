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
	# Move them to safe XMMs to be safe since we'll clobber XMM0-XMM5 in calculations.
	movsd   %xmm0, %xmm6      # XMM6 = alpha
	movsd   %xmm1, %xmm7      # XMM7 = beta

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
	leaq    (%r12,%rcx), %r8   # R8 = row_start

	# Inner loop: j from 0 to n-1
	movl    $0, %edx           # j = 0
	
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
	vxorpd  %xmm3, %xmm3       # xmm3 = 0.0 (scalar remainder accumulator)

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
