	.text
	.globl heat3d
	.p2align 4
	.type heat3d, @function

heat3d:
	# System V ABI:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A (double*)
	# %rcx = B (double*)

	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Check for early exit
	testq   %rdi, %rdi
	jle     .Ldone

	cmpl    $3, %esi
	jl      .Ldone

	# Set up registers
	movq    %rdi, %rax    # tsteps (outer loop counter)
	movq    %rsi, %r8     # n

	# Pre-compute strides in bytes
	# r9 = n * 8
	leaq    (%rsi, %rsi, 8), %r9

	# r11 = n * n
	movq    %rsi, %r11
	imulq   %rsi, %r11

	# r10 = n * n * 8
	# r11 is n*n, so r10 = r11 * 8
	leaq    (%r11, %r11, 7), %r10

	# limit = n - 2
	leaq    -2(%r8), %r12

	# Main time loop
.Ltime_loop:
	decq    %rax
	jl      .Ldone

	# Phase 1: A -> B
	# src = A (%rdx), dst = B (%rcx)
	movq    $1, %rbx        # i = 1
.Li_loop_b:
	cmpq    %rbx, %r12
	ja      .Li_loop_b_done

	# Calculate base offset for i: i * n*n*8
	movq    %rbx, %rax
	imulq   %r10, %rax      # %rax = i * n*n*8

	# Base pointers for this i
	leaq    (%rdx, %rax), %r13  # %r13 = A + i*n*n*8
	leaq    (%rcx, %rax), %r14  # %r14 = B + i*n*n*8

	# j loop
	movq    $1, %r11        # j = 1
.Lj_loop_b:
	cmpq    %r11, %r12
	ja      .Lj_loop_b_done

	# Calculate offset for j: j * n*8
	movq    %r11, %rax
	imulq   %r9, %rax       # %rax = j * n*8

	# Pointers for k=0
	leaq    (%r13, %rax), %r13  # %r13 = A + (i*n+j)*n*8 (A_ij0)
	leaq    (%r14, %rax), %r10  # %r10 = B + (i*n+j)*n*8 (B_ij0)

	# k loop
	movq    $1, %r15
.Lk_loop_b:
	cmpq    %r15, %r12
	ja      .Lk_loop_b_done

	# Calculate A pointer: A_ij0 + k*8
	# Use %rax as temporary
	movq    %r15, %rax
	imulq   $8, %rax
	leaq    (%r13, %rax), %rax  # %rax = A + (i*n+j)*n + k

	# Load values
	# %xmm0 = A[k]
	# %xmm1 = A[k-1]
	# %xmm2 = A[k+1]
	# %xmm3 = A[k-n]
	# %xmm4 = A[k+n]
	# %xmm5 = A[k-n*n]
	# %xmm6 = A[k+n*n]

	movupd  (%rax), %xmm0
	movupd  -8(%rax), %xmm1
	movupd  8(%rax), %xmm2

	# For j-neighbor, offset is -n*8 and +n*8
	# r9 = n*8
	# We need A[k-n] and A[k+n]
	# These are at offsets -r9 and +r9 from A[k]
	# But we can't use register displacement directly in movupd like that in all cases.
	# Let's compute the addresses.
	# Actually, AT&T syntax allows register displacement only if it's a simple form.
	# movupd -%r9(%rax) is invalid. We must compute the address.
	
	# Let's use separate registers for the base addresses of the neighbors.
	# Or compute the effective address.
	
	# Address for A[k-n] = A[k] - n*8 = %rax - %r9
	# Address for A[k+n] = A[k] + n*8 = %rax + %r9
	# Address for A[k-n*n] = A[k] - n*n*8 = %rax - %r10
	# Address for A[k+n*n] = A[k] + n*n*8 = %rax + %r10
	
	# Since we cannot do movupd -%r9(%rax), we need to add/subtract to a register.
	# Let's use %r11, %r14, %r15 are used.
	# We are using %rax for A[k].
	# We need temp registers for the other addresses.
	# Available: %r11, %r13, %r14 are used for base pointers.
	# We can reuse %rax for the address computation if we save it, but we need A[k] address for the next step too.
	# Better to compute the neighbor addresses in free registers.
	# Free GPRs: None really, except we can reuse %rax after loading.
	# Wait, we can load A[k] first, then compute other addresses.
	
	# Let's restructure.
	# 1. Load A[k] into xmm0
	# 2. Compute addr_left = %rax - 8, load A[k-1]
	# 3. Compute addr_right = %rax + 8, load A[k+1]
	# 4. Compute addr_jm = %rax - %r9, load A[k-n]
	# 5. Compute addr_jp = %rax + %r9, load A[k+n]
	# 6. Compute addr_im = %rax - %r10, load A[k-n*n]
	# 7. Compute addr_ip = %rax + %r10, load A[k+n*n]
	
	# We need a scratch register for these addresses.
	# %r11 is used as j counter. %r13, %r14 are base.
	# We can use %rax itself if we are careful, but we need to keep %rax for A[k] address?
	# No, once we load A[k], we don't need %rax anymore for that purpose.
	# But we need to store to B[k] later. We can recompute or save.
	# Let's save A[k] address in a register? No, just recompute or use the same logic for store.
	
	# Let's use %r11 (j counter) temporarily? No, we need j.
	# Let's use %r15 (k counter)? No, we need k for store.
	# We have %r8, %r9, %r10, %r12 used for constants/limits.
	# %rbx (i), %r11 (j), %r15 (k) are loop vars.
	# %r13, %r14 are base for current i.
	# We can use %rax for address calculation.
	
	# We already have %rax = A[k] address.
	# Load A[k]
	movupd  (%rax), %xmm0
	
	# Compute and load A[k-1]
	# %rax is A[k]. A[k-1] is %rax - 8.
	# We can use lea to compute address in another register?
	# Or just subtract 8 from %rax, load, then add 8 back?
	# That's safe.
	
	# However, we need to do this for multiple offsets.
	# It's better to have the base pointer and add offsets.
	# Let's store the base pointer for this (i,j,k) element in a register?
	# Actually, we can just do:
	
	# Load A[k-1]
	subq    $8, %rax
	movupd  (%rax), %xmm1
	addq    $8, %rax  # %rax is A[k] again
	
	# Load A[k+1]
	addq    $8, %rax  # %rax is A[k+1]
	movupd  (%rax), %xmm2
	subq    $16, %rax # %rax is A[k] - 8? No.
	# This is getting messy.
	
	# Better approach: Keep %rax = A[k]. Use other registers for neighbor addresses.
	# We need 5 more addresses. We only have a few GPRs.
	# We can use %r11 (j) if we save/restore? No.
	# We can use %r15 (k) if we save/restore? No.
	# We can use %rbx (i)? No.
	
	# Actually, we can compute the address in %rax, load, and then change %rax.
	# But we need the base %r13 (A_ij0) to recompute if needed.
	# Let's just use %rax as the current address and modify it.
	
	# %rax = A[k]
	movupd  (%rax), %xmm0
	
	# A[k-1]
	subq    $8, %rax
	movupd  (%rax), %xmm1
	addq    $16, %rax  # %rax is now A[k+1]
	
	# A[k+1]
	movupd  (%rax), %xmm2
	subq    $8, %rax   # %rax is now A[k]
	
	# A[k-n]
	# Address = %rax - %r9
	# We need to subtract %r9 from %rax.
	subq    %r9, %rax
	movupd  (%rax), %xmm3
	addq    %r9, %rax   # %rax is now A[k]
	
	# A[k+n]
	addq    %r9, %rax
	movupd  (%rax), %xmm4
	subq    %r9, %rax   # %rax is now A[k]
	
	# A[k-n*n]
	subq    %r10, %rax
	movupd  (%rax), %xmm5
	addq    %r10, %rax  # %rax is now A[k]
	
	# A[k+n*n]
	addq    %r10, %rax
	movupd  (%rax), %xmm6
	subq    %r10, %rax  # %rax is now A[k]
	
	# Now %rax is back to A[k] address.
	
	# Save A[k]
	movsd   %xmm0, %xmm7

	# Compute laplacian: (A[k-1] + A[k+1] + A[k-n] + A[k+n] + A[k-n*n] + A[k+n*n]) - 6*A[k]

	# Sum pairs
	addsd   %xmm2, %xmm1    # xmm1 = A[k-1] + A[k+1]
	addsd   %xmm4, %xmm3    # xmm3 = A[k-n] + A[k+n]
	addsd   %xmm6, %xmm5    # xmm5 = A[k-n*n] + A[k+n*n]

	# Total sum
	addsd   %xmm3, %xmm1    # xmm1 = sum k-dir
	addsd   %xmm5, %xmm1    # xmm1 = total sum of neighbors

	# Subtract 6*A[k]
	# 6.0 is in .LC0
	mulsd   .LC0(%rip), %xmm0  # xmm0 = 6 * A[k]
	subsd   %xmm0, %xmm1       # xmm1 = laplacian

	# Result = A[k] + 0.125 * laplacian
	# 0.125 is in .LC1
	mulsd   .LC1(%rip), %xmm1  # xmm1 = 0.125 * laplacian
	addsd   %xmm7, %xmm1       # xmm1 = A[k] + 0.125 * laplacian

	# Store to B
	# We need B[k] address.
	# %r10 is B_ij0. %r15 is k.
	# B[k] = %r10 + %r15 * 8
	# We can compute this.
	movq    %r15, %rax
	imulq   $8, %rax
	leaq    (%r10, %rax), %rax  # %rax = B + (i*n+j)*n + k
	movupd  %xmm1, (%rax)

	incq    %r15
	jmp     .Lk_loop_b
.Lk_loop_b_done:

	# Next j
	incq    %r11
	jmp     .Lj_loop_b
.Lj_loop_b_done:

	# Next i
	incq    %rbx
	jmp     .Li_loop_b
.Li_loop_b_done:

	# Phase 2: B -> A
	# src = B (%rcx), dst = A (%rdx)
	# Swap roles: src is now %rcx, dst is now %rdx

	movq    $1, %rbx        # i = 1
.Li_loop_a:
	cmpq    %rbx, %r12
	ja      .Li_loop_a_done

	# Calculate base offset for i: i * n*n*8
	movq    %rbx, %rax
	imulq   %r10, %rax      # %rax = i * n*n*8

	# Base pointers for this i (src is B, dst is A)
	leaq    (%rcx, %rax), %r13  # %r13 = B + i*n*n*8 (src)
	leaq    (%rdx, %rax), %r14  # %r14 = A + i*n*n*8 (dst)

	# j loop
	movq    $1, %r11        # j = 1
.Lj_loop_a:
	cmpq    %r11, %r12
	ja      .Lj_loop_a_done

	# Calculate offset for j: j * n*8
	movq    %r11, %rax
	imulq   %r9, %rax       # %rax = j * n*8

	# Pointers for k=0
	leaq    (%r13, %rax), %r13  # %r13 = src_ij0
	leaq    (%r14, %rax), %r10  # %r10 = dst_ij0

	# k loop
	movq    $1, %r15
.Lk_loop_a:
	cmpq    %r15, %r12
	ja      .Lk_loop_a_done

	# Calculate src pointer
	movq    %r15, %rax
	imulq   $8, %rax
	leaq    (%r13, %rax), %rax  # %rax = src + (i*n+j)*n + k

	# Load values
	movupd  (%rax), %xmm0
	
	# A[k-1]
	subq    $8, %rax
	movupd  (%rax), %xmm1
	addq    $16, %rax  # %rax is now src[k+1]
	
	# A[k+1]
	movupd  (%rax), %xmm2
	subq    $8, %rax   # %rax is now src[k]
	
	# A[k-n]
	subq    %r9, %rax
	movupd  (%rax), %xmm3
	addq    %r9, %rax   # %rax is now src[k]
	
	# A[k+n]
	addq    %r9, %rax
	movupd  (%rax), %xmm4
	subq    %r9, %rax   # %rax is now src[k]
	
	# A[k-n*n]
	subq    %r10, %rax
	movupd  (%rax), %xmm5
	addq    %r10, %rax  # %rax is now src[k]
	
	# A[k+n*n]
	addq    %r10, %rax
	movupd  (%rax), %xmm6
	subq    %r10, %rax  # %rax is now src[k]
	
	# Save src[k]
	movsd   %xmm0, %xmm7

	# Compute laplacian
	addsd   %xmm2, %xmm1
	addsd   %xmm4, %xmm3
	addsd   %xmm6, %xmm5
	addsd   %xmm3, %xmm1
	addsd   %xmm5, %xmm1

	mulsd   .LC0(%rip), %xmm0
	subsd   %xmm0, %xmm1

	mulsd   .LC1(%rip), %xmm1
	addsd   %xmm7, %xmm1

	# Store to dst
	movq    %r15, %rax
	imulq   $8, %rax
	leaq    (%r10, %rax), %rax
	movupd  %xmm1, (%rax)

	incq    %r15
	jmp     .Lk_loop_a
.Lk_loop_a_done:

	# Next j
	incq    %r11
	jmp     .Lj_loop_a
.Lj_loop_a_done:

	# Next i
	incq    %rbx
	jmp     .Li_loop_a
.Li_loop_a_done:

	# Next timestep
	jmp     .Ltime_loop

.Ldone:
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.section .rodata
	.align 8
.LC0:
	.quad 0x4018000000000000  # 6.0
.LC1:
	.quad 0x3FC0000000000000  # 0.125

	.section .note.GNU-stack,"",@progbits
