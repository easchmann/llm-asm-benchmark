	.text
	.globl	syrk
	.p2align	4

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save inputs
	movq	%rdi, %r12		# %r12 = n
	movq	%rsi, %r15		# %r15 = m
	vmovsd	%xmm0, %xmm2	# %xmm2 = alpha
	vmovsd	%xmm1, %xmm3	# %xmm3 = beta
	movq	%r8,	%rcx		# %rcx = C base (volatile)
	movq	%r9,	%rbx		# %rbx = A base (callee-saved)

	# Precompute strides and vector counts
	movq	%r15, %r10		# %r10 = m
	shlq	$3, %r10		# %r10 = A_stride = m * 8
	movq	%r12, %r11		# %r11 = n
	shlq	$3, %r11		# %r11 = C_stride = n * 8

	movq	%r15, %rax
	shrq	$3, %rax		# %rax = vec_count = m / 8
	movq	%rax, %r9		# %r9 = vec_count

	movq	%r15, %rax
	andq	$7, %rax		# %rax = tail_len = m % 8
	movq	%rax, %r8		# %r8 = tail_len

	# Initialize pointers for i=0
	movq	%rbx, %r13		# %r13 = A_i_ptr
	movq	%rcx, %r14		# %r14 = C_i_ptr

	movq	$0, %rax		# i = 0
	movq	%rax, %r12		# Wait, r12 is n. Let's use a different register for i.
	# We don't have free 64-bit callee-saved registers except the ones we saved.
	# r12, r13, r14, r15, rbx are saved.
	# r12 = n
	# r13 = A_i_ptr
	# r14 = C_i_ptr
	# r15 = m
	# rbx = A_base
	# We need i, j.
	# Let's use r12 for i? No, r12 is n.
	# Let's use rdi for i? rdi is volatile, but we already moved n to r12. So rdi is free.
	# Let's use rsi for j? rsi is volatile, but we already moved m to r15. So rsi is free.
	# However, using volatile registers for loop counters is fine.
	
	movq	$0, %rdi		# i = 0

.Li_loop:
	cmpq	%r12, %rdi		# if i >= n, exit
	jge	.Ldone

	# Initialize j loop
	movq	%rbx, %r13		# Wait, r13 is A_i_ptr. 
	# We need A_j_ptr for the inner loop.
	# Let's use rax for A_j_ptr (volatile).
	# And rdi for i, rsi for j.
	
	movq	%rbx, %rax		# A_j_ptr = A_base
	movq	$0, %rsi		# j = 0

.Lj_loop:
	cmpq	%rsi, %rdi		# if j > i, exit inner loop
	jg	.Lnext_i

	# Zero accumulator
	vpxor	%ymm0, %ymm0, %ymm0

	# Vector k-loop
	movq	%r9, %rcx		# %rcx = vec_count
	movq	%r13, %rdx		# %rdx = A_i_ptr copy
	movq	%rax, %r8		# %r8 = A_j_ptr copy (tail_len was in r8, but we can reuse it since we recomputed tail_len logic or just use a different reg)
	# Actually, r8 held tail_len. Let's move tail_len to a safer place or recompute.
	# Let's just recompute tail_len in a volatile reg if needed, or save it.
	# Let's save tail_len in r10? No, r10 is A_stride.
	# Let's save tail_len in r11? No, r11 is C_stride.
	# Let's just use r8 for A_j_ptr copy and recompute tail_len later.
	
	movq	%r15, %r8		# Reuse r8 for A_j_ptr? No, we need tail_len.
	# Let's use r10 for A_j_ptr copy? r10 is A_stride.
	# Let's use r11 for A_j_ptr copy? r11 is C_stride.
	# Let's use r14 for A_j_ptr copy? r14 is C_i_ptr.
	# Let's use r15 for A_j_ptr copy? r15 is m.
	
	# It is getting crowded. Let's re-evaluate register usage.
	# Callee-saved: rbx, r12, r13, r14, r15
	# rbx: A_base
	# r12: n
	# r13: A_i_ptr
	# r14: C_i_ptr
	# r15: m
	# Volatile: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
	# r8: was C_base, now free? No, C_base is rcx.
	# Let's use:
	# rax: A_j_ptr (inner loop variable)
	# rcx: vec_count
	# rdx: A_i_ptr (inner loop variable, copy of r13)
	# r8: A_j_ptr (inner loop variable, copy of rax)
	# r9: vec_count (original)
	# r10: A_stride
	# r11: C_stride
	# rdi: i
	# rsi: j
	# tail_len: need to store. Let's store it in r8 initially, then move to r9? No, r9 is vec_count.
	# Let's just compute tail_len on the fly in the tail section using m (r15).
	
	# So:
	movq	%r9, %rcx		# count
	movq	%r13, %rdx		# ptr_i
	movq	%rax, %r8		# ptr_j

	cmpq	$0, %rcx
	je	.Lk_vec_done

.Lk_vec_body:
	vmovupd	(%rdx), %ymm1
	vmovupd	(%r8), %ymm4
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	
	addq	$64, %rdx
	addq	$64, %r8
	decq	%rcx
	jnz	.Lk_vec_body

.Lk_vec_done:
	# Tail handling
	# Compute tail_len = m % 8
	movq	%r15, %rax
	andq	$7, %rax
	cmpq	$0, %rax
	je	.Lk_done

	vxorps	%xmm7, %xmm7, %xmm7	# tail_sum = 0

.Ltail_loop:
	vmovsd	(%rdx), %xmm1
	vmovsd	(%r8), %xmm4
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm7, %xmm7
	
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rax
	jnz	.Ltail_loop

.Lk_done:
	# Reduce %ymm0 to scalar in %xmm0
	vextractf128	$1, %ymm0, %xmm1	# High 4
	vaddpd	%xmm1, %xmm0, %xmm0	# [s0+s4, s1+s5, s2+s6, s3+s7]
	
	# Reduce %xmm0: [a, b, c, d] -> a+b+c+d
	# Shufpd: want [b, a, d, c] to add to [a, b, c, d] -> [a+b, a+b, c+d, c+d]
	# Immediate: 01 00 11 10 = 0x1A? No.
	# vshufpd imm8: bits 1:0 select lane 0, 3:2 select lane 1, 5:4 select lane 2, 7:6 select lane 3
	# We want result lane 0 to be src lane 1 (b). So bits 1:0 = 01.
	# We want result lane 1 to be src lane 0 (a). So bits 3:2 = 00.
	# We want result lane 2 to be src lane 3 (d). So bits 5:4 = 11.
	# We want result lane 3 to be src lane 2 (c). So bits 7:6 = 10.
	# Binary: 10 11 00 01 = 0xB1.
	vshufpd	$0xB1, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# [a+b, a+b, c+d, c+d]
	
	# Add lane 0 and lane 2
	# movhlps moves high 64 bits of src to low 64 bits of dst
	movhlps	%xmm0, %xmm1	# %xmm1 = [c+d, c+d, x, x]
	vaddpd	%xmm1, %xmm0, %xmm0	# [a+b+c+d, ...]
	
	# Add tail sum
	vaddsd	%xmm7, %xmm0, %xmm0

	# Compute C[i][j] = alpha * dot + beta * C[i][j]
	# Address: C_i_ptr + j * 8
	# C_i_ptr is in %r14. j is in %rsi.
	vmovsd	(%r14, %rsi, 8), %xmm4
	
	# alpha * dot
	vmulsd	%xmm0, %xmm2, %xmm1	# %xmm1 = alpha * dot
	
	# beta * C
	vmulsd	%xmm4, %xmm3, %xmm4	# %xmm4 = beta * C
	
	# Add
	vaddsd	%xmm4, %xmm1, %xmm1	# %xmm1 = alpha*dot + beta*C
	
	# Store
	vmovsd	%xmm1, (%r14, %rsi, 8)

	# Update A_j_ptr
	addq	%r10, %rax		# A_j_ptr += A_stride
	
	incq	%rsi
	jmp	.Lj_loop

.Lnext_i:
	incq	%rdi
	cmpq	%r12, %rdi
	jge	.Ldone

	# Update A_i_ptr and C_i_ptr
	addq	%r10, %r13		# A_i_ptr += A_stride
	addq	%r11, %r14		# C_i_ptr += C_stride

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
