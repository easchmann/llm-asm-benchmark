# heat3d: 3-D heat equation explicit stencil
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Layout: element (i,j,k) is at index (i*n + j)*n + k
# Only interior points 1 <= i,j,k <= n-2 are updated.
# B = A + 0.125*(Di A + Dj A + Dk A), then swap A and B.
# Repeat for tsteps full steps (2*tsteps half-steps).

	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load 0.125 constant and broadcast to ymm15
	vmovapd	.LC0(%rip), %ymm15

	# Set up counters and constants
	# rdi = 2 * tsteps (number of half-steps)
	movq	%rdi, %r14          # r14 = original tsteps
	leaq	(,%rdi,2), %rdi     # rdi = 2*tsteps

	# r15 = n
	movq	%rsi, %r15

	# r13 = 8*n (bytes per j-line within an i-plane)
	movq	%rsi, %r13
	shlq	$3, %r13

	# r12 = 8*n*n (bytes per i-plane)
	movq	%rsi, %r12
	imulq	%r13, %r12

	# r11 = end of vector part over k: largest k such that 4k+1 <= n-1 and k >= 1
	# i.e., k goes from 1 to min(n-2, (n-1)/4*4-1)... 
	# Vector loop: k starts at 1, processes 4 doubles at a time (k, k+1, k+2, k+3)
	# Need k+3 <= n-2, so k <= n-5. But we also need k >= 1.
	# Actually, the vector part loads 4 consecutive doubles starting at offset 8*k.
	# These are elements k, k+1, k+2, k+3. We need k+3 <= n-2, so k <= n-5.
	# Also k >= 1.
	# Number of vector iterations: if n-2 >= 4, we can do (n-2-1)/4 iterations... 
	# Let me think differently. k ranges from 1 to n-2 inclusive for scalar.
	# For vector: start at k=1, do 4 elements at k, k+1, k+2, k+3.
	# Need k+3 <= n-2 => k <= n-5.
	# So vector k goes from 1 to n-5 (if n-5 >= 1, i.e., n >= 6).
	# After vector, scalar handles remaining k from (last_vector_k+4) to n-2.
	
	# Let me use a different approach: 
	# vector_k_end = 1 + ((n-2 - 1) & ~3) ... no.
	# Vector part: k from 1, step 4, while k+3 <= n-2.
	# So max k for vector start = n-5.
	# Number of vector iterations = max(0, (n-5 - 1 + 3)/4) = max(0, (n-3)/4) if integer...
	# Let's just compute: vec_k_limit = ((n - 2) / 4) * 4 + 1
	# if n-2 >= 4. Otherwise no vector part.
	
	# vec_end = 1 + (((n-2) & ~3) & ~3) ... 
	# n-2 interior points total. Vector handles groups of 4 starting at k=1.
	# Points k=1..4, 5..8, etc.
	# Last group starts at k = 1 + 4*m where 1+4*m+3 <= n-2 => 4*m+4 <= n-2 => m <= (n-6)/4
	# So last vector k = 1 + 4 * ((n-6)/4) if n>=6.
	# Scalar starts after that.
	
	# Simpler: 
	# vec_k_start = 1
	# vec_k_end (exclusive for k) = 1 + (((n-2) / 4) * 4)
	#   but only if (n-2) >= 4, else vec_k_end = 1 (no vector)
	#   Actually if n-2 < 4, no vector iterations.
	#   (n-2)/4 floor * 4 gives how many full groups of 4 fit in n-2 positions starting at 1.
	#   Positions 1..n-2, count = n-2. Full groups of 4: floor((n-2)/4) groups.
	#   Vector k values: 1, 5, 9, ..., up to 1 + 4*(floor((n-2)/4)-1) if floor((n-2)/4) >= 1.
	#   After vector, scalar k starts at 1 + 4*floor((n-2)/4) to n-2.
	
	# Let vec_count = (n-2) / 4 (integer division). 
	# Vector loop runs vec_count times if vec_count > 0.
	# Scalar loop runs from k = 1 + 4*vec_count to n-2.
	
	# Compute vec_count
	movq	%rsi, %r11          # r11 = n
	subq	$2, %r11             # r11 = n-2
	movq	%r11, %rax
	shrq	$2, %rax             # rax = (n-2)/4
	movq	%rax, %r11           # r11 = vec_count

	# rdi = 2*tsteps half-steps to do
.Lhalf_loop:
	testq	%rdi, %rdi
	je	.Ldone_all

	# rdx = source, rcx = destination
	# Loop over i from 1 to n-2
	movq	$1, %r8

.Li_loop:
	# i < n-1?
	movq	%r15, %rax
	decq	%rax
	cmpq	%rax, %r8
	jge	.Lj_done

	# Loop over j from 1 to n-2
	movq	$1, %r9

.Lj_loop:
	movq	%r15, %rax
	decq	%rax
	cmpq	%rax, %r9
	jge	.Li_next

	# Compute byte offset for line (i, j): offset = (i*n + j) * 8*n = i*r12 + j*r13
	movq	%r8, %rax
	imulq	%r12, %rax
	movq	%r9, %rcx
	imulq	%r13, %rcx
	addq	%rcx, %rax

	# Source line base for (i, j)
	movq	%rdx, %rbp
	addq	%rax, %rbp

	# Destination line base for (i, j)
	movq	%rcx, %rbx
	addq	%rax, %rbx

	# Line i-1: rbp - r12
	subq	%r12, %rbp, %r14_tmp
	# Wait, I need to be careful with registers. Let me use:
	# line_i   = rbp (source center line)
	# line_i-1 = rbp - r12
	# line_i+1 = rbp + r12
	# line_j-1 = rbp - r13
	# line_j+1 = rbp + r13
	# dest line = rbx

	movq	%rbp, %r14
	subq	%r12, %r14         # r14 = line i-1
	movq	%rbp, %r12
	addq	%r12, %r12         # r12 = line i+1 (oops, r12 is 8*n*n, can't destroy it)
	
	# I need to save r12 and r13. Let me use different strategy.
	# Precompute the six pointer offsets relative to rbp.
	# I'll use:
	# ptr_im1 = rbp - r12  (save r12 value first)
	# ptr_ip1 = rbp + r12
	# ptr_jm1 = rbp - r13
	# ptr_jp1 = rbp + r13
	# ptr_i   = rbp
	# dst     = rbx

	# Save r12 and r13 values in registers I won't need
	# r12 = 8*n*n, r13 = 8*n
	# I'll compute the six base pointers and keep them.
	
	# Let me redo: use rbp = center line, and compute the others into available registers.
	# Available: r12, r13 are needed as constants. 
	# I'll save 8*n and 8*n*n in r12 and r13, and compute the six pointers into 
	# rbp (i), and then use rax, rcx, and stack or other regs.
	
	# Actually, let me just compute offsets and use rbp as base, adding offsets on the fly.
	
	# For each k, I need:
	# A[i-1,j,k] at rbp - r12 + 8*k
	# A[i+1,j,k] at rbp + r12 + 8*k
	# A[i,j-1,k] at rbp - r13 + 8*k
	# A[i,j+1,k] at rbp + r13 + 8*k
	# A[i,j,k]   at rbp + 8*k
	# A[i,j,k-1] at rbp + 8*k - 8
	# A[i,j,k+1] at rbp + 8*k + 8
	# B[i,j,k]   at rbx + 8*k

	# Vector part: k from 1, step 4, count = r11
	movq	%r11, %rax          # rax = vec_count
	cmpq	$0, %rax
	jle	.Lskip_vector

	movq	$1, %r10            # r10 = k = 1

.Lvec_loop:
	cmpq	%r11, %r10
	jge	.Lvec_done

	# c = rbp + 8*r10
	leaq	(,%r10,8), %rcx
	addq	%rbp, %rcx          # rcx = &A[i,j,k]

	# d_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
	# A[i+1,j,k] at rcx + r12
	# A[i-1,j,k] at rcx - r12
	# 2*A[i,j,k] = A[i,j,k] + A[i,j,k]

	# d_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
	# A[i,j+1,k] at rcx + r13
	# A[i,j-1,k] at rcx - r13

	# d_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
	# A[i,j,k+1] at rcx + 8
	# A[i,j,k-1] at rcx - 8

	# Load 4 doubles each

	# ymm0 = A[i,j,k..k+3] (center)
	vmovupd	(%rcx), %ymm0
	# ymm1 = A[i+1,j,k..k+3]
	vmovupd	%r12(%rcx), %ymm1
	# ymm2 = A[i-1,j,k..k+3]
	vmovupd	-%r12(%rcx), %ymm2
	# ymm3 = A[i,j+1,k..k+3]
	vmovupd	%r13(%rcx), %ymm3
	# ymm4 = A[i,j-1,k..k+3]
	vmovupd	-%r13(%rcx), %ymm4
	# ymm5 = A[i,j,k+1..k+4] (for d_k: need k+1 and k-1)
	# A[i,j,k+1..k+4] at rcx+8
	vmovupd	8(%rcx), %ymm5
	# Need A[i,j,k-1..k+2] at rcx-8
	vmovupd	-8(%rcx), %ymm6  # Wait, I only have ymm0-ymm15. Let me use ymm6, ymm7.

	# Actually, for d_k:
	# d_k = (k+1) - 2*(k) + (k-1)
	# I need four values at k-1, k, k+1 for 4 consecutive k's:
	# For k, k+1, k+2, k+3:
	#   d_k[k]   = A[k+1] - 2*A[k] + A[k-1]
	#   d_k[k+1] = A[k+2] - 2*A[k+1] + A[k]
	#   d_k[k+2] = A[k+3] - 2*A[k+2] + A[k+1]
	#   d_k[k+3] = A[k+4] - 2*A[k+3] + A[k+2]
	# So I need A[k-1], A[k], A[k+1], A[k+2], A[k+3], A[k+4]
	# That's 6 values. I have:
	# ymm0 = A[k..k+3]
	# ymm5 = A[k+1..k+4] (at rcx+8)
	# Need A[k-1] and A[k-1..k+2]? No, for the 4 d_k values I need:
	# A[k-1], A[k], A[k+1] for first
	# A[k], A[k+1], A[k+2] for second
	# A[k+1], A[k+2], A[k+3] for third
	# A[k+2], A[k+3], A[k+4] for fourth
	# So I need A[k-1..k+4] = 6 doubles.
	# I can load:
	#   ymm6 at rcx-8: A[k-1..k+2]
	#   ymm5 at rcx+8: A[k+1..k+4]
	# And ymm0 at rcx: A[k..k+3]
	# From ymm6 I get A[k-1], A[k], A[k+1], A[k+2]
	# From ymm0 I get A[k], A[k+1], A[k+2], A[k+3]
	# From ymm5 I get A[k+1], A[k+2], A[k+3], A[k+4]

	vmovupd	-8(%rcx), %ymm6
	vmovupd	8(%rcx), %ymm5

	# d_i = ymm1 - 2*ymm0 + ymm2
	vaddpd	%ymm0, %ymm0, %ymm7      # ymm7 = 2*center
	vsubpd	%ymm7, %ymm1, %ymm7      # ymm7 = A[i+1] - 2*A[i]
	vaddpd	%ymm2, %ymm7, %ymm7      # ymm7 = d_i = A[i+1] - 2*A[i] + A[i-1]

	# d_j = ymm3 - 2*ymm0 + ymm4
	vaddpd	%ymm0, %ymm0, %ymm1      # ymm1 = 2*center (reuse)
	vsubpd	%ymm1, %ymm3, %ymm1      # ymm1 = A[j+1] - 2*A[j]
	vaddpd	%ymm4, %ymm1, %ymm1      # ymm1 = d_j

	# d_k: for 4 consecutive k values
	# d_k[0] = A[k+1] - 2*A[k] + A[k-1]
	# d_k[1] = A[k+2] - 2*A[k+1] + A[k]
	# d_k[2] = A[k+3] - 2*A[k+2] + A[k+1]
	# d_k[3] = A[k+4] - 2*A[k+3] + A[k+2]
	
	# Let me extract or use vector ops.
	# I'll compute element by element using vector shifts... but that's complex.
	# Alternative: compute d_k for each of the 4 positions separately.
	
	# d_k vector: 
	# pos 0: ymm5[0] - 2*ymm0[0] + ymm6[0]
	# pos 1: ymm5[1] - 2*ymm0[1] + ymm6[1]
	# pos 2: ymm5[2] - 2*ymm0[2] + ymm6[2]
	# pos 3: ymm5[3] - 2*ymm0[3] + ymm6[3]
	# Wait: 
	# A[k+1] for pos 0 is ymm5[0] (since ymm5 = A[k+1..k+4])
	# A[k] for pos 0 is ymm0[0]
	# A[k-1] for pos 0 is ymm6[0] (since ymm6 = A[k-1..k+2])
	# A[k+2] for pos 1 is ymm5[1]
	# A[k+1] for pos 1 is ymm0[1]
	# A[k] for pos 1 is ymm6[1]
	# A[k+3] for pos 2 is ymm5[2]
	# A[k+2] for pos 2 is ymm0[2]
	# A[k+1] for pos 2 is ymm6[2]
	# A[k+4] for pos 3 is ymm5[3]
	# A[k+3] for pos 3 is ymm0[3]
	# A[k+2] for pos 3 is ymm6[3]
	
	# So d_k = ymm5 - 2*ymm0 + ymm6 !
	vaddpd	%ymm0, %ymm0, %ymm3      # ymm3 = 2*center (reuse ymm3)
	vsubpd	%ymm3, %ymm5, %ymm3      # ymm3 = A[k+1..k+4] - 2*A[k..k+3]
	vaddpd	%ymm6, %ymm3, %ymm3      # ymm3 = d_k

	# sum = d_i + d_j + d_k = ymm7 + ymm1 + ymm3
	vaddpd	%ymm1, %ymm7, %ymm7      # ymm7 = d_i + d_j
	vaddpd	%ymm3, %ymm7, %ymm7      # ymm7 = d_i + d_j + d_k

	# result = center + 0.125 * sum
	vmulpd	%ymm15, %ymm7, %ymm7     # ymm7 = 0.125 * sum
	vaddpd	%ymm0, %ymm7, %ymm7      # ymm7 = result

	# Store to rbx + 8*r10
	leaq	(,%r10,8), %rax
	addq	%rbx, %rax
	vmovupd	%ymm7, (%rax)

	addq	$4, %r10
	jmp	.Lvec_loop

.Lvec_done:
.Lskip_vector:
	# Scalar part: k from 1 + 4*vec_count to n-2
	# vec_count is in r11, so start_k = 1 + 4*r11
	leaq	(,%r11,4), %r10
	addq	$1, %r10                  # r10 = start k for scalar

.Lscalar_loop:
	# k < n-1?
	movq	%r15, %rax
	decq	%rax
	cmpq	%rax, %r10
	jge	.Lscalar_done

	leaq	(,%r10,8), %rcx
	addq	%rbp, %rcx                # rcx = &A[i,j,k]

	# d_i
	vmovupd	%r12(%rcx), %xmm1
	vmovupd	-%r12(%rcx), %xmm2
	vmovupd	(%rcx), %xmm0
	vaddpd	%xmm0, %xmm0, %xmm3
	vsubpd	%xmm3, %xmm1, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm3

	# d_j
	vmovupd	%r13(%rcx), %xmm1
	vmovupd	-%r13(%rcx), %xmm2
	vaddpd	%xmm0, %xmm0, %xmm4
	vsubpd	%xmm4, %xmm1, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm4

	# d_k
	vmovupd	8(%rcx), %xmm1
	vmovupd	-8(%rcx), %xmm2
	vaddpd	%xmm0, %xmm0, %xmm5
	vsubpd	%xmm5, %xmm1, %xmm5
	vaddpd	%xmm2, %xmm5, %xmm5

	# sum
	vaddpd	%xmm4, %xmm3, %xmm3
	vaddpd	%xmm5, %xmm3, %xmm3

	# result
	vmulpd	%ymm15, %xmm3, %xmm3
	vaddpd	%xmm0, %xmm3, %xmm3

	# store
	vmovupd	%xmm3, 0(%rbx,%rcx,0)  # Hmm, rbx + 8*r10
	# Actually: leaq (,%r10,8), %rax; addq %rbx, %rax; vmovupd %xmm3, (%rax)
	leaq	(,%r10,8), %rax
	addq	%rbx, %rax
	vmovupd	%xmm3, (%rax)

	incq	%r10
	jmp	.Lscalar_loop

.Lscalar_done:
	# Next j
	addq	$1, %r9
	jmp	.Lj_loop

.Li_next:
	# Next i
	addq	$1, %r8
	jmp	.Li_loop

.Lj_done:
	# Swap source and destination
	xchgq	%rdx, %rcx
	decq	%rdi
	jmp	.Lhalf_loop

.Ldone_all:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section	.rodata
	.align 8
.LC0:
	.long	0x3F800000, 0x00000000   # 0.125 as double
	.size	.LC0, 8

	.section	.note.GNU-stack,"",@progbits
