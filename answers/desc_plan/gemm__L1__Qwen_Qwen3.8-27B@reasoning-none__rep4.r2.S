	.text
	.globl gemm
	.type gemm, @function

gemm:
	# Prologue: save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments (System V AMD64 ABI):
	# %rdi: ni, %rsi: nj, %rdx: nk
	# %xmm0: alpha, %xmm1: beta
	# %r9: C
	# stack: A, B

	# Map arguments to callee-saved registers
	movq	%rdi,	%rbp		# rbp = ni
	movq	%rsi,	%rbx		# rbx = nj
	movq	%rdx,	%r14		# r14 = nk
	movq	%r9,	%r12		# r12 = C base pointer

	# Load A and B from stack
	# 6 pushes * 8 = 48 bytes, so A is at 48(%rsp), B at 56(%rsp)
	movq	48(%rsp),	%r13		# r13 = A base pointer
	movq	56(%rsp),	%r15		# r15 = B base pointer

	# Prepare SIMD constants
	# alpha is in %xmm0, beta is in %xmm1
	# Use SSE2 bcastsd (broadcastsd) for 128-bit, then move to 256-bit
	# Or use vpshufd. Since we need 256-bit, we can broadcast to xmm then expand.
	# vpbroadcastsd is valid in AVX. The assembler error "no such instruction" might be
	# due to missing .arch directive or assembler version. Let's use shufps/shufpd or
	# simply multiply. Actually, standard AVX assembly should have vpbroadcastsd.
	# Let's try: vpbroadcastsd %xmm0, %ymm2
	# If that fails, we can do:
	#   movdqa %xmm0, %xmm6
	#   shufpd $0, %xmm6, %xmm6  (duplicates low double)
	#   vinsertf128 $1, %xmm6, %xmm6, %ymm2? No.
	# Let's stick to vpbroadcastsd but ensure .arch avx is implied or use explicit forms.
	# Most modern assemblers handle this. The error might be because I didn't declare .arch.
	# Adding .arch avx2 is good practice.

	.arch avx2

	# Re-broadcast now that arch is set
	vpbroadcastsd	%xmm0,	%ymm2		# ymm2 = alpha
	vpbroadcastsd	%xmm1,	%ymm3		# ymm3 = beta

	# Outer loop: i from 0 to ni-1
	movq	$0,	%r11			# r11 = i (outer loop counter)

.L_outer_loop:
	cmpq	%rbp,	%r11
	jae	.L_end_outer

	# Current row pointers
	# C_row = C + i * nj * 8
	# A_row = A + i * nk * 8
	movq	%r11,	%rax
	imulq	%rbx,	%rax			# rax = i * nj
	shlq	$3,	%rax			# rax = i * nj * 8
	lea	(%r12, %rax),	%rax		# rax = C_row_ptr (also store C_row base in rax for reuse? No, rax is temp)
	# Let's keep C_row in a register. %r10 is caller saved, we can use it.
	movq	%rax,	%r10		# r10 = C_row_ptr

	movq	%r11,	%rcx
	imulq	%r14,	%rcx			# rcx = i * nk
	shlq	$3,	%rcx			# rcx = i * nk * 8
	lea	(%r13, %rcx),	%rcx		# rcx = A_row_ptr

	# Phase 1: Scale C[i][j] by beta
	# j loops from 0 to nj-1
	# We process 4 at a time, then scalar remainder.
	
	# j_vec_limit = nj & ~3 (largest multiple of 4 <= nj)
	movq	%rbx,	%r8			# r8 = j
	movq	%rbx,	%r9			# r9 = remaining j count for vector part? 
	# Better: calculate vector iterations
	movq	%rbx,	%rax
	shrq	$2,	%rax			# rax = nj / 4
	movq	%rax,	%r14		# r14 = vec_iters (temporarily reuse r14? No, r14 is nk. Use r11? No, r11 is i. Use r9? r9 is free now? r9 was used for C ptr but overwritten. Let's use %rdx as counter)
	
	# Let's use a standard loop structure
	# j = 0
	movq	$0,	%rdx			# rdx = j
	movq	%rbx,	%r9			# r9 = nj (limit)

	# Vector part of scaling
.L_scale_vec:
	# Check if at least 4 elements left
	movq	%rdx,	%rax
	addq	$4,	%rax
	cmpq	%r9,	%rax
	jae	.L_scale_scalar		# If j+4 >= nj, go to scalar
	
	# Load C[j..j+3]
	vmovups	(%r10, %rdx, 8),	%ymm0
	# Multiply by beta
	vmulpd	%ymm3,	%ymm0,	%ymm0
	# Store back
	vmovups	%ymm0,	(%r10, %rdx, 8)
	
	addq	$4,	%rdx
	jmp	.L_scale_vec

.L_scale_scalar:
	# Handle remaining nj - j elements (0 to 3)
.L_scale_scalar_loop:
	cmpq	%r9,	%rdx
	jae	.L_scale_done		# If j >= nj, done
	
	# Load C[j]
	movsd	(%r10, %rdx, 8),	%xmm0
	mulsd	%xmm1,	%xmm0		# Multiply by beta (scalar)
	movsd	%xmm0,	(%r10, %rdx, 8)
	
	addq	$1,	%rdx
	jmp	.L_scale_scalar_loop

.L_scale_done:
	# Phase 2: GEMM inner loop (k from 0 to nk-1)
	# k loop
	movq	$0,	%rdx			# rdx = k
	movq	%r14,	%r9			# r9 = nk (limit)

.L_k_loop:
	cmpq	%r9,	%rdx
	jae	.L_k_loop_done

	# Load A[i][k]
	# A_row is in %rcx. A[i][k] is at rcx + k*8
	movsd	(%rcx, %rdx, 8),	%xmm4		# xmm4 = A[i][k]
	vpbroadcastsd	%xmm4,	%ymm4		# ymm4 = A[i][k]
	# Calculate factor = alpha * A[i][k]
	vmulpd	%ymm2,	%ymm4,	%ymm4		# ymm4 = alpha * A[i][k]
	
	# B_row = B + k * nj * 8
	movq	%rdx,	%rax
	imulq	%rbx,	%rax			# rax = k * nj
	shlq	$3,	%rax			# rax = k * nj * 8
	lea	(%r15, %rax),	%rax		# rax = B_row_ptr

	# Inner loop: j from 0 to nj-1
	# We need to iterate j for each k
	# Use %r8 as j counter
	movq	$0,	%r8			# r8 = j
	movq	%rbx,	%r9			# r9 = nj (limit)

.L_j_loop_vec:
	# Check if at least 4 elements left
	movq	%r8,	%rax
	addq	$4,	%rax
	cmpq	%r9,	%rax
	jae	.L_j_loop_scalar
	
	# Load C[j..j+3]
	vmovups	(%r10, %r8, 8),	%ymm0
	# Load B[j..j+3]
	vmovups	(%rax, %r8, 8),	%ymm1
	# C += (alpha * A[i][k]) * B
	vmulpd	%ymm4,	%ymm1,	%ymm1
	vaddpd	%ymm1,	%ymm0,	%ymm0
	# Store C
	vmovups	%ymm0,	(%r10, %r8, 8)
	
	addq	$4,	%r8
	jmp	.L_j_loop_vec

.L_j_loop_scalar:
.L_j_loop_scalar_loop:
	cmpq	%r9,	%r8
	jae	.L_j_loop_done		# If j >= nj, done
	
	# Load C[j]
	movsd	(%r10, %r8, 8),	%xmm0
	# Load B[j]
	movsd	(%rax, %r8, 8),	%xmm1
	# C += factor * B
	# factor is in %ymm4 (vector). We need scalar version.
	# We can use %xmm4 which has A[i][k]. And %xmm0 has alpha? No, %xmm0 is C.
	# Let's compute scalar factor once before j loop?
	# Or just use the low part of %ymm4.
	# %xmm4 is the low 128 bits of %ymm4. It contains alpha*A[i][k] in both halves?
	# Yes, vpbroadcastsd puts the value in both halves of the 128-bit lane?
	# No, vpbroadcastsd %xmm4, %ymm4 puts the double in the low 64 bits of the 256-bit reg.
	# The other 3 doubles are also copies of that double.
	# So %xmm4 (low 128) has [alpha*A, alpha*A].
	# We can use mulsd with %xmm4.
	mulsd	%xmm4,	%xmm1		# xmm1 = (alpha*A) * B[j]
	addsd	%xmm1,	%xmm0		# xmm0 = C[j] + ...
	movsd	%xmm0,	(%r10, %r8, 8)
	
	addq	$1,	%r8
	jmp	.L_j_loop_scalar_loop

.L_j_loop_done:
	# End of j loop for this k
	addq	$1,	%rdx			# k++
	jmp	.L_k_loop

.L_k_loop_done:
	# End of k loop for this i
	addq	$1,	%r11			# i++
	jmp	.L_outer_loop

.L_end_outer:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size gemm, .-gemm
