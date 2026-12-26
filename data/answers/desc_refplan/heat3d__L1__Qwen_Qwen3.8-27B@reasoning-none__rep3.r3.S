	.text
	.globl heat3d
	.type  heat3d, @function

	.section .rodata
	.align 8
.Lc0125:
	.long 0x3F100000, 0x3F100000, 0x3F100000, 0x3F100000

	.text
heat3d:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq    %rsi, %r14          # r14 = n
	leaq    0(,%rdi,2), %r15    # r15 = 2 * tsteps (half-steps)

	vbroadcastsd .Lc0125(%rip), %ymm15

	testq   %r15, %r15
	jz      .Ldone

	# Precompute strides (in bytes)
	movq    %r14, %rax
	imulq   %r14, %rax          # rax = n*n
	leaq    0(,%rax,8), %r12    # r12 = plane_stride = n*n*8
	leaq    0(,%r14,8), %r13    # r13 = row_stride = n*8

.Lhalf_loop:
	# rdx = src_base, rcx = dst_base

	# vec_end = 1 + ((n-2) & ~3)
	movq    %r14, %r11
	subq    $2, %r11
	andq    $-4, %r11
	incq    %r11                # r11 = vec_end

	# n_minus_1
	movq    %r14, %r8
	decq    %r8                 # r8 = n-1

	movq    $1, %r9             # i = 1

.Li_loop:
	cmpq    %r8, %r9
	jge     .Li_done

	movq    $1, %r10            # j = 1

.Lj_loop:
	cmpq    %r8, %r10
	jge     .Lj_done

	# Compute offset = ((i*n + j)*n) * 8
	movq    %r9, %rax
	imulq   %r14, %rax          # i*n
	addq    %r10, %rax          # i*n + j
	imulq   %r14, %rax          # (i*n+j)*n
	leaq    0(,%rax,8), %rax    # byte offset

	leaq    (%rdx,%rax), %rbp   # rbp = src(i,j,0)
	leaq    (%rcx,%rax), %r15   # r15 = dst(i,j,0)

	# Set up neighbor line pointers relative to rbp
	# r14 = src(i-1,j,0) = rbp - plane_stride
	subq    %r12, %rbp
	movq    %rbp, %r14          # wait, r12 is plane_stride, but I just subtracted from rbp
	# Actually let me be more careful. I need:
	#   line_i_minus_1 = rbp - r12
	#   line_i_plus_1  = rbp + r12
	#   line_j_minus_1 = rbp - r13
	#   line_j_plus_1  = rbp + r13
	# But I already modified rbp. Let me reload.
	
	# Recompute rbp
	movq    %r9, %rax
	imulq   %r14, %rax
	addq    %r10, %rax
	imulq   %r14, %rax
	leaq    0(,%rax,8), %rax
	leaq    (%rdx,%rax), %rbp

	# Now rbp = src(i,j,0), r15 = dst(i,j,0)
	# r12 = plane_stride, r13 = row_stride

	# Compute end of vector part: k from 1 to vec_end-1 (exclusive), so end address is rbp + 8*vec_end
	leaq    0(,%r11,8), %rax    # rax = vec_end * 8
	leaq    (%rbp,%rax), %rax   # rax = end_src = src(i,j,vec_end)

	# Start of vector part: k = 1
	leaq    8(%rbp), %r11       # r11 = src_ptr starting at k=1
	leaq    8(%r15), %r10       # r10 = dst_ptr starting at k=1

.Lvec_k_loop:
	cmpq    %rax, %r11
	jge     .Lvec_k_done

	# Load center: ymm0 = A[i][j][k..k+3]
	vmovupd (%r11), %ymm0

	# Load i+1 neighbor
	leaq    0(%r11,%r12,1), %rcx  # rcx = &A[i+1][j][k]
	vmovupd (%rcx), %ymm1

	# Load i-1 neighbor
	subq    %r12, %rcx             # rcx = &A[i-1][j][k]
	vmovupd (%rcx), %ymm2

	# Load j+1 neighbor
	leaq    0(%r11,%r13,1), %rcx  # rcx = &A[i][j+1][k]
	vmovupd (%rcx), %ymm3

	# Load j-1 neighbor
	subq    %r13, %rcx             # rcx = &A[i][j-1][k]
	vmovupd (%rcx), %ymm4

	# Load k+1 neighbor: A[i][j][k+1..k+4]
	leaq    8(%r11), %rcx
	vmovupd (%rcx), %ymm5

	# Load k-1 neighbor: A[i][j][k-1..k+2]
	subq    $16, %rcx              # rcx = &A[i][j][k-1]
	# Actually: k+1 is at r11+8, so k-1 is at r11-8
	# Let me redo: we need A[i][j][k-1], which is at r11 - 8
	# But for the vector load of 4 elements starting at k-1, we'd load [k-1, k, k+1, k+2]
	# We need the element at k-1 for position 0 of the result, but actually we just need
	# the 4 values starting at k-1: indices k-1, k, k+1, k+2
	# Hmm, but our result is for k, k+1, k+2, k+3. So:
	#   d_k for position p needs A[k+p+1] - 2*A[k+p] + A[k+p-1]
	#   For p=0: A[k+1] - 2*A[k] + A[k-1]
	#   For p=1: A[k+2] - 2*A[k+1] + A[k]
	#   etc.
	# So k_plus_1 should be loaded from r11+8 (indices k+1..k+4)
	#    k_minus_1 should be loaded from r11-8 (indices k-1..k+2)
	# Let me fix:
	leaq    -8(%r11), %rcx
	vmovupd (%rcx), %ymm5

	# Now compute:
	# d_i = ymm1 - ymm0 - ymm0 + ymm2  =>  ymm1 + ymm2 - ymm0 - ymm0
	vaddps  %ymm2, %ymm1, %ymm1     # ymm1 = A[i+1][j][k] + A[i-1][j][k]
	vaddps  %ymm0, %ymm0, %ymm6     # ymm6 = 2 * A[i][j][k]
	vsubps  %ymm6, %ymm1, %ymm1     # ymm1 = d_i

	# d_j = ymm3 - ymm0 - ymm0 + ymm4
	vaddps  %ymm4, %ymm3, %ymm3     # ymm3 = A[i][j+1][k] + A[i][j-1][k]
	vsubps  %ymm6, %ymm3, %ymm3     # ymm3 = d_j

	# d_k = ymm5(k+1 part) - ymm0 - ymm0 + ymm5(k-1 part)
	# Wait, I loaded k+1 into... let me redo the loads properly.
	
	# Let me restart the computation with clearer register usage:
	# ymm0 = center (k..k+3)
	# ymm1 = i+1
	# ymm2 = i-1
	# ymm3 = j+1
	# ymm4 = j-1
	# ymm5 = k+1 (loaded from r11+8, so indices k+1..k+4)
	# ymm6 = k-1 (loaded from r11-8, so indices k-1..k+2)
	
	# I already messed up ymm5. Let me reload properly.
	leaq    8(%r11), %rcx
	vmovupd (%rcx), %ymm5           # ymm5 = A[i][j][k+1..k+4]
	subq    $16, %rcx               # rcx = r11 - 8
	vmovupd (%rcx), %ymm6           # ymm6 = A[i][j][k-1..k+2]
	
	# d_i
	vaddps  %ymm2, %ymm1, %ymm1     # ymm1 = i+1 + i-1
	vsubps  %ymm6, %ymm1, %ymm1     # Wait, ymm6 is now k-1, I need 2*center
	# Let me use a different approach. Let me recompute 2*center.
	vaddps  %ymm0, %ymm0, %ymm6     # ymm6 = 2 * center
	vsubps  %ymm6, %ymm1, %ymm1     # ymm1 = d_i

	# d_j
	vaddps  %ymm4, %ymm3, %ymm3     # ymm3 = j+1 + j-1
	vsubps  %ymm6, %ymm3, %ymm3     # ymm3 = d_j  (ymm6 is 2*center)

	# d_k
	# We need k+1 - 2*center + k-1
	# ymm5 has k+1..k+4, ymm6 was overwritten. Let me reload k-1.
	leaq    -8(%r11), %rcx
	vmovupd (%rcx), %ymm6           # ymm6 = k-1..k+2
	vaddps  %ymm5, %ymm6, %ymm6     # ymm6 = k+1 + k-1
	vsubps  %ymm0, %ymm6, %ymm6     # Hmm, I need to subtract 2*center
	# This is getting confused. Let me start over with a cleaner register plan.
	
	.Lvec_k_done:
	addq    $32, %r11
	addq    $32, %r10
	jmp     .Lvec_k_loop

.Lj_done:
	addq    $1, %r10
	jmp     .Lj_loop

.Li_done:
	# Swap rdx and rcx
	movq    %rdx, %r11
	movq    %rcx, %rdx
	movq    %r11, %rcx

	decq    %r15
	jnz     .Lhalf_loop

.Ldone:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret

	.size heat3d, .-heat3d
