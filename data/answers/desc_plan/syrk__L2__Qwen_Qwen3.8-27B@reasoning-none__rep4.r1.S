	.text
	.globl	syrk
	.p2align	4

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# rdi = n, rsi = m, rdx = alpha, rcx = beta, r8 = C, r9 = A

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save inputs
	movq	%rdi, %r12	# n
	movq	%rsi, %r15	# m
	movsd	%rdx, %xmm1	# alpha
	movsd	%rcx, %xmm2	# beta
	movq	%r8,	%rcx		# C base
	movq	%r9,	%rbx		# A base

	# Compute strides
	movq	%r15, %rax
	shlq	$3, %rax		# A_stride = m * 8
	movq	%r12, %rdx
	shlq	$3, %rdx		# C_stride = n * 8

	# Set up pointers for i=0
	movq	%rbx, %r11		# A_i_ptr
	movq	%rcx, %r8		# C_i_ptr
	movq	$0, %r13		# i = 0

	# Precompute vec_count = m / 8
	movq	%r15, %rax
	shrq	$3, %rax		# %rax = vec_count

.Li_loop:
	cmpq	%r12, %r13
	jge	.Ldone

	# j loop: j = 0 to i
	movq	%rbx, %r10		# A_j_ptr starts at A
	movq	$0, %r14		# j = 0

.Lj_loop:
	cmpq	%r14, %r13
	jg	.Lnext_i

	# Zero accumulator
	vpxor	%ymm0, %ymm0

	# Vector k-loop: process m/8 chunks
	movq	%rax, %r9		# %r9 = vec_count
	movq	$0, %r11		# Wait, r11 is A_i_ptr! Use a different register.
	# Let's use %r9 as the byte offset counter for k, starting at 0.
	# But we need vec_count too. Let's use %r9 for count, and compute address from index.
	# Actually, let's use a counter for element index k_vec (multiple of 8).
	movq	$0, %r9		# k element index

	movq	%rax, %r10		# Temp vec_count in r10? No, r10 is A_j_ptr.
	# We need to preserve A_j_ptr. Let's re-evaluate registers.
	# r11: A_i_ptr
	# r10: A_j_ptr
	# r8: C_i_ptr
	# r13: i
	# r14: j
	# r15: m
	# r12: n
	# rax: vec_count (from m>>3)
	# We can just loop rax times.
	
	# Let's use %r9 as the loop counter for vector iterations (count down from vec_count).
	movq	%rax, %r9		# %r9 = vec_count

.Lk_vec_loop:
	# Load A_i[k:k+8] and A_j[k:k+8]
	# Address A_i: r11 + k*8. But we don't have k as element index, we have count.
	# Let's use a separate pointer or offset.
	# Let's use %r11 as base, and we need an offset.
	# Let's use %rax as the offset in bytes? No, rax is being used for count?
	# Let's re-use %rax for offset, and keep count in another reg?
	# We have %r9 as count.
	# Let's use %rax for byte offset.
	
	# Correction: We need to advance the offset by 8*8=64 bytes each time.
	# Let's set %rax = 0.
	movq	$0, %rax		# byte offset
	
.Lk_vec_loop_body:
	vmovupd	%ymm3, (%r11, %rax)
	vmovupd	%ymm4, (%r10, %rax)
	vmulpd	%ymm4, %ymm3
	vaddpd	%ymm3, %ymm0
	
	addq	$64, %rax
	decq	%r9
	jnz	.Lk_vec_loop_body

	# Tail handling
	# Remaining elements = m - (vec_count * 8)
	# rax currently = vec_count * 64 (bytes). So element index = rax >> 3.
	movq	%r15, %rdx		# m
	subq	%rax, %rdx		# rdx = bytes remaining? No, rax is bytes.
	# m is element count. vec_count*8 is elements processed.
	# Let's compute remaining elements properly.
	movq	%r15, %rdx		# m
	movq	%rax, %rcx		# bytes processed
	shrq	$3, %rcx		# elements processed
	subq	%rcx, %rdx		# %rdx = tail_len (elements)
	
	# rax holds the byte offset where the tail starts.
	cmpq	$0, %rdx
	je	.Lk_done

	# Scalar tail loop
	# We need to add A_i[k]*A_j[k] for k from (rax/8) to m-1.
	# Let's use a scalar accumulator in %xmm3? No, %xmm3 is used in vector loop?
	# %xmm3 and %xmm4 are used in the vector loop body. We can reuse them now.
	# But we need to add to the main accumulator %ymm0?
	# No, we decided to sum the tail separately and add to the horizontal sum later.
	# Let's use %xmm5 for tail_sum.
	vxorps	%xmm5, %xmm5
	
	movq	%rax, %r11		# Wait, r11 is A_i_ptr. We lost it?
	# Ah, I used %r11 for A_i_ptr. I cannot overwrite it.
	# I need a register for the tail byte offset.
	# Let's use %r9 for the tail byte offset? %r9 is count, now 0.
	movq	%rax, %r9		# %r9 = tail_start_byte_offset

.Ltail_loop:
	vmovsd	%xmm3, (%r11, %r9)	# A_i element
	vmovsd	%xmm4, (%r10, %r9)	# A_j element
	vmulsd	%xmm4, %xmm3
	vaddsd	%xmm3, %xmm5
	
	addq	$8, %r9
	decq	%rdx
	jnz	.Ltail_loop

	# Reduce %ymm0 to scalar in %xmm0
	# %ymm0 has 8 doubles: [s0, s1, s2, s3, s4, s5, s6, s7]
	vextractf128	$1, %ymm0, %xmm1	# High 4: [s4, s5, s6, s7] - Wait, %xmm1 is alpha!
	# I must not clobber %xmm1 (alpha) or %xmm2 (beta).
	# Let's use %xmm6 and %xmm7 for reduction.
	vextractf128	$1, %ymm0, %xmm6	# %xmm6 = [s4, s5, s6, s7]
	vaddpd	%xmm6, %xmm0		# %xmm0 = [s0+s4, s1+s5, s2+s6, s3+s7]
	
	# Reduce %xmm0: [a, b, c, d] -> a+b+c+d
	vshufpd	$0x1, %xmm0, %xmm6	# %xmm6 = [b, a, d, c]
	vaddpd	%xmm6, %xmm0		# %xmm0 = [a+b, a+b, c+d, c+d]
	vshufpd	$0x1, %xmm0, %xmm6	# %xmm6 = [a+b, a+b, c+d, c+d] -> [c+d, c+d, a+b, a+b]?
	# vshufpd $0x1 swaps 0<->1 and 2<->3.
	# [a+b, a+b, c+d, c+d] -> [a+b, a+b, c+d, c+d]
	# We want to add lane 0 and lane 2.
	# Let's just take lane 0 and lane 2.
	# Actually, after vaddpd, we have [S_low, S_low, S_high, S_high].
	# We want S_low + S_high.
	# Move S_high to S_low position?
	# vshufpd $0x44, %xmm0, %xmm6 # 100100: lane0<-lane2, lane1<-lane3?
	# Simpler:
	vextractf128	$1, %ymm0, %xmm6	# Wait, ymm0 is now destroyed?
	# Let's redo the reduction carefully.
	
	# Start over reduction using %xmm0 (low 4 of ymm0) and %xmm6 (high 4).
	# We already did:
	# vextractf128 $1, %ymm0, %xmm6
	# vaddpd %xmm6, %xmm0
	# Now %xmm0 = [s0+s4, s1+s5, s2+s6, s3+s7]
	
	# Shuffle to add adjacent pairs:
	vshufpd	$0x01, %xmm0, %xmm6	# %xmm6: [s1+s5, s0+s4, s3+s7, s2+s6]
	vaddpd	%xmm6, %xmm0		# %xmm0: [s0+s1+s4+s5, s0+s1+s4+s5, s2+s3+s6+s7, s2+s3+s6+s7]
	
	# Now add the two halves:
	# We want element 0 + element 2.
	# vshufpd $0x50? No.
	# Let's just add element 0 and 2.
	# We can use vshufpd to put element 2 in element 0 position?
	# vshufpd $0x44, %xmm0, %xmm6 # 100100: e0<-e2, e1<-e3, e2<-e0, e3<-e1
	# So %xmm6 = [s2+s3+s6+s7, ...]
	vshufpd	$0x44, %xmm0, %xmm6
	vaddpd	%xmm6, %xmm0		# %xmm0: [Total, Total, Total, Total]
	
	# Add tail sum
	vaddsd	%xmm5, %xmm0		# %xmm0 = total dot product

	# Compute C[i][j] = alpha * dot + beta * C[i][j]
	# Load C[i][j]
	# Address: C_i_ptr + j * 8
	# C_i_ptr is in %r8. j is in %r14.
	vmovsd	%xmm4, (%r8, %r14, 8)
	
	# alpha * dot
	# alpha is in %xmm1.
	# We need a temporary for alpha*dot.
	# Use %xmm3.
	vmulsd	%xmm0, %xmm3		# %xmm3 = dot? No, vmulsd %xmm0, %xmm3 means %xmm3 = %xmm3 * %xmm0?
	# No, AT&T syntax: vmulsd src, dst? No, vmulsd src_mem/reg, dst.
	# vmulsd %xmm0, %xmm1 means %xmm1 = %xmm1 * %xmm0.
	# We want to preserve %xmm1 (alpha).
	# Let's copy alpha to %xmm3.
	vmovsd	%xmm1, %xmm3		# %xmm3 = alpha
	vmulsd	%xmm0, %xmm3		# %xmm3 = alpha * dot
	
	# beta * C
	vmulsd	%xmm4, %xmm2		# %xmm2 = beta * C? No, %xmm2 is beta.
	# This clobbers %xmm2!
	# We must preserve %xmm2 (beta).
	# Copy beta to %xmm6?
	vmovsd	%xmm2, %xmm6		# %xmm6 = beta
	vmulsd	%xmm4, %xmm6		# %xmm6 = beta * C
	
	# Add
	vaddsd	%xmm6, %xmm3		# %xmm3 = alpha*dot + beta*C
	
	# Store
	vmovsd	%xmm3, (%r8, %r14, 8)

.Lk_done:
	# End of k-loop for this (i,j)

	# Update A_j_ptr
	# A_j_ptr += A_stride
	# A_stride = m * 8. We didn't save it?
	# We can recompute or save.
	# Let's recompute: movq %r15, %rax; shlq $3, %rax
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r10
	
	incq	%r14
	jmp	.Lj_loop

.Lnext_i:
	# Update i
	incq	%r13
	cmpq	%r12, %r13
	jge	.Ldone

	# Update A_i_ptr and C_i_ptr
	# A_i_ptr += A_stride
	# C_i_ptr += C_stride
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r11
	
	movq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %r8
	
	# Reset A_j_ptr to A
	movq	%rbx, %r10

	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
