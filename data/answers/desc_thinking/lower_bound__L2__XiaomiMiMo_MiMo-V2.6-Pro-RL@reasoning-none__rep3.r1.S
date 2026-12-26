	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	// Arguments:
	// rdi = n
	// rsi = sorted
	// rdx = q
	// rcx = keys
	// r8  = idx

	// Check if arrays are large enough for vectorization
	cmpq	$8, %rdi
	jl	.Lscalar_n_loop_start
	cmpq	$8, %rdx
	jl	.Lscalar_loop_start

.Lvector_outer_loop:
	// rdx = remaining count
	cmpq	$8, %rdx
	jl	.Lvector_done

	// Load keys: 4 in ymm8, 4 in ymm10
	vmovdqu	(%rcx), %ymm8
	vmovdqu	32(%rcx), %ymm10

	// Initialize bounds
	vpxor	%xmm1, %xmm1, %xmm1				// ymm1 = lo1 = 0
	vpxor	%xmm2, %xmm2, %xmm2				// ymm2 = lo2 = 0

	// ymm3 = hi1 = n (replicated)
	vmovd	%edi, %xmm3
	vpbroadcastd %xmm3, %ymm3

	// ymm5 = hi2 = n (replicated)
	vmovd	%edi, %xmm5
	vpbroadcastd %xmm5, %ymm5

.Lvector_inner_loop:
	// --- Process first 4 lanes ---
	vpaddd	%ymm3, %ymm1, %ymm4				// ymm4 = lo1 + hi1
	vpsrld	$1, %ymm4, %ymm4				// ymm4 = mid1
	
	vpmovzxdq %xmm4, %ymm6					// ymm6 = mid1 indices (qwords 0,1)
	vpshufd	$0x4e, %xmm4, %xmm4				// xmm4 = upper half
	vpmovzxdq %xmm4, %ymm7					// ymm7 = mid1 indices (qwords 2,3)

	// Gather sorted[mid1] manually
	movq	(%rsi, %xmm6, 8), %rax
	movq	8(%rsi, %xmm6, 8), %r9
	vpinsrq	$0, %rax, %xmm0, %xmm9
	vpinsrq	$1, %r9, %xmm9, %xmm9
	movq	(%rsi, %xmm7, 8), %rax
	movq	8(%rsi, %xmm7, 8), %r9
	vpinsrq	$0, %rax, %xmm0, %xmm12
	vpinsrq	$1, %r9, %xmm12, %xmm12
	vinserti128 $1, %xmm12, %ymm9, %ymm9		// ymm9 = sorted[mid1]

	// Compare sorted[mid1] >= keys1
	vpcmpgtd %ymm9, %ymm8, %ymm0				// masks: 0 if >= keys, 0xFFFFFFFF if < keys
	// Update bounds
	vpaddd	%ymm0, %ymm6, %ymm13				// ymm13 = mid1 + 1 (if mask=-1)
	vpaddd	%ymm0, %ymm7, %ymm14				// ymm14 = mid1 + 1 (if mask=-1)
	vpblendd $0x33, %ymm13, %ymm1, %ymm1		// ymm1 = lo1 updated
	vpblendd $0xCC, %ymm14, %ymm1, %ymm1
	// hi update: blend mid1 where mask is 0
	vpcmpeqd %ymm0, %ymm0, %ymm15				// ymm15 = all 1s
	pxor	%xmm0, %xmm15, %xmm15				// ymm15 = all 0s (just to be safe)
	vpcmpeqd %ymm0, %ymm0, %ymm15
	vpxor	%xmm0, %xmm15, %xmm15				// ymm15 = ~mask (all 1s where sorted >= keys)
	vpblendd $0x33, %ymm6, %ymm3, %ymm3
	vpblendd $0xCC, %ymm7, %ymm3, %ymm3

	// --- Process second 4 lanes ---
	vpaddd	%ymm5, %ymm2, %ymm4				// ymm4 = lo2 + hi2
	vpsrld	$1, %ymm4, %ymm4				// ymm4 = mid2
	
	vpmovzxdq %xmm4, %ymm6					// ymm6 = mid2 indices
	vpshufd	$0x4e, %xmm4, %xmm4
	vpmovzxdq %xmm4, %ymm7					// ymm7 = mid2 indices

	// Gather sorted[mid2]
	movq	(%rsi, %xmm6, 8), %rax
	movq	8(%rsi, %xmm6, 8), %r9
	vpinsrq	$0, %rax, %xmm0, %xmm9
	vpinsrq	$1, %r9, %xmm9, %xmm9
	movq	(%rsi, %xmm7, 8), %rax
	movq	8(%rsi, %xmm7, 8), %r9
	vpinsrq	$0, %rax, %xmm0, %xmm12
	vpinsrq	$1, %r9, %xmm12, %xmm12
	vinserti128 $1, %xmm12, %ymm9, %ymm9

	// Compare
	vpcmpgtd %ymm9, %ymm10, %ymm0
	// Update lo2
	vpaddd	%ymm0, %ymm6, %ymm13
	vpaddd	%ymm0, %ymm7, %ymm14
	vpblendd $0x33, %ymm13, %ymm2, %ymm2
	vpblendd $0xCC, %ymm14, %ymm2, %ymm2
	// Update hi2
	vpblendd $0x33, %ymm6, %ymm5, %ymm5
	vpblendd $0xCC, %ymm7, %ymm5, %ymm5

	// Check for convergence
	vpcmpeqd %ymm1, %ymm3, %ymm6
	vpcmpeqd %ymm2, %ymm5, %ymm7
	vpand	%ymm7, %ymm6, %ymm6
	vptest	%ymm6, %ymm6
	jnz	.Lvector_outer_loop_done

	jmp	.Lvector_inner_loop

.Lvector_outer_loop_done:
	// Store results
	vmovd	%xmm1, (%r8)
	vpextrd $1, %xmm1, 8(%r8)
	vpextrd $2, %xmm1, 16(%r8)
	vpextrd $3, %xmm1, 24(%r8)
	vextracti128 $1, %ymm1, %xmm1
	vmovd	%xmm1, 32(%r8)
	vpextrd $1, %xmm1, 40(%r8)
	vpextrd $2, %xmm1, 48(%r8)
	vpextrd $3, %xmm1, 56(%r8)

	// Advance pointers
	addq	$64, %rcx					// keys
	addq	$64, %r8					// idx
	subq	$8, %rdx					// remaining keys
	jmp	.Lvector_outer_loop

.Lvector_done:
	// Process remaining keys with scalar code
	cmpq	$0, %rdx
	je	.Ldone

.Lscalar_loop_start:
	// Scalar processing for remaining keys
	// rbx = n
	movq	%rdi, %rbx
	movq	%rdx, %r12

.Lscalar_loop:
	cmpq	$0, %r12
	je	.Ldone

	// Load key
	movq	(%rcx), %rax					// rax = keys[t]

	// lo = 0, hi = n
	xorq	%rdi, %rdi					// rdi = lo
	movq	%rbx, %rsi					// rsi = hi

.Lscalar_inner_loop:
	// while lo < hi
	cmpq	%rsi, %rdi
	je	.Lscalar_inner_done

	// t := (lo + hi) div 2
	leaq	(%rdi, %rsi), %r9				// r9 = lo + hi
	shrq	$1, %r9					// r9 = (lo + hi) >> 1

	// sorted[t]
	movq	(%rbx, %r9, 8), %r10				// r10 = sorted[t]

	// if sorted[t] < keys[t] then lo = t + 1 else hi = t
	cmpq	%rax, %r10
	jge	.Lscalar_update_hi

	leaq	1(%r9), %rdi					// lo = t + 1
	jmp	.Lscalar_inner_loop

.Lscalar_update_hi:
	movq	%r9, %rsi					// hi = t
	jmp	.Lscalar_inner_loop

.Lscalar_inner_done:
	// store idx[t] = lo
	movq	%rdi, (%r8)

	// advance pointers
	addq	$8, %rcx					// keys
	addq	$8, %r8					// idx
	decq	%r12
	jmp	.Lscalar_loop

.Lscalar_n_loop_start:
	// Small n, use scalar code
	movq	%rdi, %rbx
	movq	%rdx, %r12
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
