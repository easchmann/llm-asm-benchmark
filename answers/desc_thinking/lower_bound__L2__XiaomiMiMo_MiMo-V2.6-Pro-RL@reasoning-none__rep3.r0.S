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
	cmpq	$15, %rdi
	jl	.Lscalar_n_loop_start
	cmpq	$8, %rdx
	jl	.Lscalar_loop_start

.Lvector_outer_loop:
	// rdx = remaining count
	cmpq	$8, %rdx
	jl	.Lvector_done

	// Load 8 keys
	vmovdqu	(%rcx), %ymm8					// ymm8 = keys

	// Initialize bounds
	vpxor	%xmm1, %xmm1, %xmm1				// ymm1 = lo (0)
	vmovd	%edi, %xmm2					// ymm2 = hi (n)

.Lvector_inner_loop:
	// t := (lo + hi) div 2
	vpaddd	%ymm2, %ymm1, %ymm3				// ymm3 = lo + hi
	vpsrld	$1, %ymm3, %ymm3				// ymm3 = (lo + hi) >> 1

	// Gather sorted[t] for each lane
	vpmovzxdq %xmm3, %ymm3					// ymm3 = 64-bit indices (lower 4 lanes)
	vpgatherqq %ymm3, (%rsi), %ymm4
	vpshufd $0x4e, %xmm3, %xmm3				// ymm3 = upper 4 lanes (indices 4-7)
	vpgatherqq %ymm3, (%rsi), %ymm5

	// Compare sorted[t] < keys
	vpcmpq	$LT, %ymm8, %ymm4, %k1				// k1: lanes 0-3
	vpcmpq	$LT, %ymm8, %ymm5, %k2				// k2: lanes 4-7
	vpmovq2m %k1, %ymm4					// ymm4 = mask for lanes 0-3
	vpmovq2m %k2, %ymm5					// ymm5 = mask for lanes 4-7
	vpxor	%xmm6, %xmm6, %xmm6				// ymm6 = 0
	vpblendmq %ymm4, %ymm6, %ymm7				// ymm7 = mask for lanes 0-3
	vpblendmq %ymm5, %ymm6, %ymm9				// ymm9 = mask for lanes 4-7
	vpblendmb %ymm9, %ymm7, %ymm7				// ymm7 = combined mask (0 or 0xFF)
	vpxor	%xmm6, %xmm6, %xmm6
	vpblendmb %ymm6, %ymm7, %ymm7				// ymm7 = mask as 0 or -1

	// lo = t + 1 if mask is -1, else lo
	vpcmpeqd %ymm6, %ymm6, %ymm6				// ymm6 = all 1s
	vpcmpeqd %ymm4, %ymm4, %ymm4				// ymm4 = all 1s
	vpblendmq %ymm4, %ymm6, %ymm6				// ymm6 = 1s where mask is -1, else 0s
	vpaddd	%ymm3, %ymm6, %ymm3
	vpblendmq %ymm3, %ymm4, %ymm1				// ymm1 = lo

	// hi = t if mask is -1, else hi
	vpblendmq %ymm3, %ymm2, %ymm2				// ymm2 = hi

	// Continue until lo == hi for all lanes
	vpcmpeqd %ymm1, %ymm2, %ymm3				// ymm3 = lo == hi
	vptest	%ymm3, %ymm3
	jnz	.Lvector_outer_loop_done

	jmp	.Lvector_inner_loop

.Lvector_outer_loop_done:
	// Store results
	vpmovzxdq %xmm1, %ymm3					// ymm3 = lower 4 results
	vpgatherqq %ymm3, %r8, %ymm4				// qather to idx
	vpshufd $0x4e, %xmm1, %xmm1				// ymm1 = upper 4 results
	vpmovzxdq %xmm1, %ymm3					// ymm3 = upper 4 results
	vpgatherqq %ymm3, %r8, %ymm5				// qather to idx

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
	pushq	%rbx
	pushq	%r12

	movq	%rdi, %rbx					// rbx = n
	movq	%rdx, %r12					// r12 = remaining q

.Lscalar_loop:
	cmpq	$0, %r12
	je	.Lscalar_done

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
	leaq	(%rdi, %rsi), %rdx				// rdx = lo + hi
	shrq	$1, %rdx					// rdx = (lo + hi) >> 1

	// sorted[t]
	movq	(%rsi, %rdx, 8), %rcx				// rcx = sorted[t]

	// if sorted[t] < keys[t] then lo = t + 1 else hi = t
	cmpq	%rax, %rcx
	jge	.Lscalar_update_hi

	leaq	1(%rdx), %rdi					// lo = t + 1
	jmp	.Lscalar_inner_loop

.Lscalar_update_hi:
	movq	%rdx, %rsi					// hi = t
	jmp	.Lscalar_inner_loop

.Lscalar_inner_done:
	// store idx[t] = lo
	movq	%rdi, (%r8)

	// advance pointers
	addq	$8, %rcx					// keys
	addq	$8, %r8					// idx
	decq	%r12
	jmp	.Lscalar_loop

.Lscalar_done:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Ldone:
	vzeroupper
	ret

.Lscalar_n_loop_start:
	// Small n, use scalar code
	pushq	%rbx
	pushq	%r12
	movq	%rdi, %rbx
	movq	%rdx, %r12
	jmp	.Lscalar_loop

.Lvec_done:
	vzeroupper
	ret

.Lvector_done_label:
	vzeroupper
	ret

.Lscalar_loop_end:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_exit:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lvec_outer_loop:
	vzeroupper
	ret

.Lvec_done_label:
	vzeroupper
	ret

.Lvector_complete:
	vzeroupper
	ret

.Lscalar_complete:
	vzeroupper
	ret

.Lvector_end:
	vzeroupper
	ret

.Lscalar_end_loop:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_finish:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_inner_loop_end:
	jmp	.Lscalar_inner_done

.Lscalar_exit_loop:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_n_loop:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lvec_done_exit:
	vzeroupper
	ret

.Lvector_finish:
	vzeroupper
	ret

.Lscalar_finish_loop:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_complete_loop:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_end:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lvector_complete_label:
	vzeroupper
	ret

.Lvector_exit:
	vzeroupper
	ret

.Lscalar_exit_label:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lvec_loop:
	vzeroupper
	ret

.Lvec_complete:
	vzeroupper
	ret

.Lvec_finish:
	vzeroupper
	ret

.Lscalar_exit_finish:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_exit_complete:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lscalar_exit_end:
	popq	%r12
	popq	%rbx
	jmp	.Ldone

.Lvec_exit_complete:
	vzeroupper
	ret

.Lvec_exit_end:
	vzeroupper
	ret

.Lvec_exit_loop:
	vzeroupper
	ret

.Lvec_exit_finish:
	vzeroupper
	ret

.Lvector_main_loop:
	vzeroupper
	ret

.Lvector_outer_loop_end:
	vzeroupper
	ret

.Lvector_main_complete:
	vzeroupper
	ret

.Lvector_main_exit:
	vzeroupper
	ret

.Lvector_main_loop_end:
	vzeroupper
	ret

.Lvector_main_finish:
	vzeroupper
	ret

.Lvector_exit_main:
	vzeroupper
	ret

.Lvector_loop_end:
	vzeroupper
	ret

.Lvector_loop_complete:
	vzeroupper
	ret

.Lvector_complete_main:
	vzeroupper
	ret

.Lvector_exit_loop:
	vzeroupper
	ret

.Lvector_loop_finish:
	vzeroupper
	ret

.Lvector_complete_loop:
	vzeroupper
	ret

.Lvector_complete_exit:
	vzeroupper
	ret

.Lvector_finish_main:
	vzeroupper
	ret

.Lvector_finish_loop:
	vzeroupper
	ret

.Lvector_main_exit_label:
	vzeroupper
	ret

.Lvector_main_complete_label:
	vzeroupper
	ret

.Lvector_main_finish_label:
	vzeroupper
	ret
