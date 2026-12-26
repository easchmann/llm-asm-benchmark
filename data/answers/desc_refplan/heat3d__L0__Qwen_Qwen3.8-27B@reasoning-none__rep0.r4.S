	.text
	.globl heat3d
	.type heat3d, @function
	.align 16

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# half-steps = 2 * tsteps
	movq	%rdi, %r15
	shlq	$1, %r15              # r15 = 2 * tsteps

	# line_bytes = 8*n
	movq	%rsi, %r12
	shlq	$3, %r12              # r12 = 8*n (bytes per line)

	# plane_bytes = 8*n*n
	movq	%rsi, %rbx
	imulq	%r12, %rbx           # rbx = n * (8*n) = 8*n*n
	movq	%rbx, %r13            # r13 = 8*n*n (bytes per i-plane)

	# n_minus_2 = n - 2
	leaq	-2(%rsi), %r14        # r14 = n - 2

	# Vector end in k units: k_max_vec = 1 + ((n-2) & -4)
	# But we need to make sure k_max_vec doesn't exceed n-2
	# Actually, the loop goes while k < n-1, so k ranges from 1 to n-2
	# Vector part: k from 1, step 4, while k+3 < n-1, i.e., k < n-4
	# So vector part handles k=1,5,9,... where k+3 < n-1
	# Let me think: we process 4 elements at a time starting at k=1
	# So we can do vector loads if k, k+1, k+2, k+3 are all valid interior indices
	# Interior: 1 <= k <= n-2
	# So k+3 <= n-2 => k <= n-5
	# We do vector if 1 <= k and k <= n-5, i.e., k from 1 to min(n-5, ...)
	# Number of vector iterations: if n-5 >= 1, then floor((n-5-1)/4) + 1 = (n-5)/4 + 1 roughly
	# 
	# Let me use a different approach: 
	# vec_k_end: the largest k such that k+3 <= n-2, i.e., k <= n-5
	# And k starts at 1, steps by 4: k = 1, 5, 9, ...
	# So the last vector k is the largest k ≡ 1 (mod 4) with k <= n-5
	# 
	# Let me just compute: if n < 6, no vector part (n-5 < 1)
	# For vector: k starts at 1, and we do vector while k+3 <= n-2
	# i.e., k <= n-5

	# For vector part: number of 4-element blocks we can process
	# k values: 1, 5, 9, ... up to the largest k where k+3 <= n-2
	# k_max_vec = largest k ≡ 1 mod 4 with k <= n-5
	# n_minus_5 = n - 5
	leaq	-5(%rsi), %rax
	cmpq	$0, %rax
	jle	.Lno_vec_init

	# We want k values 1, 5, 9, ... <= n-5
	# Count = floor((n-5 - 1) / 4) + 1 = floor((n-6)/4) + 1
	# But let me just use the k-based approach in the loop
	
.Lno_vec_init:
	# I'll handle the vector/scalar split inside the loop

	# src and dst
	movq	%rdx, %rbx          # rbx = src (A initially)
	movq	%rcx, %rcx          # rcx = dst (B initially)

	# Load 0.125
	vmovups	.LC0(%rip), %ymm15

.Lhalf_loop:
	testq	%r15, %r15
	je	.Ldone

	# src = rbx, dst = rcx

	# i loop: i = 1 to n-2
	movq	$1, %r8             # i = 1
.Li_loop:
	cmpq	%r14, %r8
	jg	.Li_loop_end

	# base for i-plane: i * 8*n*n
	imulq	%r13, %r8, %r9     # r9 = i * plane_bytes

	# j loop: j = 1 to n-2
	movq	$1, %r10
.Lj_loop:
	cmpq	%r14, %r10
	jg	.Lj_loop_end

	# line offset for j: j * 8*n
	imulq	%r12, %r10, %r11   # r11 = j * line_bytes

	# combined offset
	leaq	(%r9, %r11), %r11  # r11 = i*plane_bytes + j*line_bytes

	# centre src line
	leaq	(%rbx, %r11), %r8

	# centre dst line
	leaq	(%rcx, %r11), %r9

	# line i-1
	leaq	(%r8, %r13, -1), %r10   # r10 = &src[i-1][j][0]
	# line i+1
	leaq	(%r8, %r13, 1), %r14    # r14 = &src[i+1][j][0]
	# line j-1
	leaq	(%r8, %r12, -1), %r15   # r15 = &src[i][j-1][0]
	# line j+1
	leaq	(%r8, %r12, 1), %r13    # r13 = &src[i][j+1][0]

	# k loop starts at k=1, byte offset = 8
	movq	$8, %rax

	# Check if we can do vector: need k+3 <= n-2, i.e., byte_offset + 24 <= (n-2)*8
	# (n-2)*8 = 8*n - 16
	# rax + 24 <= 8*n - 16 => rax <= 8*n - 40
	# For the first iteration rax=8, so 8 <= 8*n-40 => 48 <= 8*n => n >= 6
	cmpq	$8, %r14              # n-2 >= 8? i.e., n >= 10? No wait
	# Actually for n=6: n-2=4, k goes 1,2,3. k=1: k+3=4=n-2, so valid.
	# For n=5: n-2=3, k goes 1,2. k=1: k+3=4 > 3, not valid.
	# So vector part valid when n-2 >= 4, i.e., n >= 6

	cmpq	$3, %r14
	jl	.Lscalar_k

	# Check if k+3 <= n-2 at current k (starting k=1)
	# k=1, need 1+3 <= n-2, i.e., 4 <= n-2, i.e., n >= 6
	cmpq	$6, %rsi
	jl	.Lscalar_k

.Lvec_k:
	# Load centre
	vmovupd	(%r8, %rax), %ymm0
	# Load i+1
	vmovupd	(%r14, %rax), %ymm1
	# Load i-1
	vmovupd	(%r10, %rax), %ymm2
	# Load j+1
	vmovupd	(%r13, %rax), %ymm3
	# Load j-1
	vmovupd	(%r15, %rax), %ymm4
	# Load k+1
	vmovupd	8(%r8, %rax), %ymm5
	# Load k-1
	vmovupd	-8(%r8, %rax), %ymm6

	# d_i = ymm1 - 2*ymm0 + ymm2
	vsubpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1

	# d_j = ymm3 - 2*ymm0 + ymm4
	vsubpd	%ymm0, %ymm3, %ymm3
	vsubpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3

	# d_k = ymm5 - 2*ymm0 + ymm6
	vsubpd	%ymm0, %ymm5, %ymm5
	vsubpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm5, %ymm5

	# result = 0.125*d_i + 0.125*d_j + 0.125*d_k + ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1

	# Store
	vmovupd	%ymm1, (%r9, %rax)

	# Advance by 32 bytes (4 doubles)
	addq	$32, %rax

	# Check if we can do another vector iteration
	# Current k = rax/8, need k+3 <= n-2
	# rax/8 + 3 <= n-2 => rax + 24 <= (n-2)*8
	# Let me just check: is the next k (rax/8) such that k+3 <= n-2?
	# k_next = rax / 8
	# Need k_next + 3 <= n-2
	# Let me compute byte_end = (n-2)*8 and check rax + 24 <= byte_end
	# Actually, let me precompute the end of valid k range in bytes
	# Valid k: 1 to n-2, byte offsets 8 to (n-2)*8
	# For vector: k, k+1, k+2, k+3 all valid => k+3 <= n-2
	# So the byte offset of the last element in the group: (k+3)*8 <= (n-2)*8
	# rax is the byte offset of the first element. The last is rax+24.
	# Need rax+24 <= (n-2)*8

	# Compute (n-2)*8 once at the top... let me just compute inline
	leaq	(%rax, $24), %r11
	movq	%r14, %r10
	shlq	$3, %r10              # r10 = (n-2)*8
	cmpq	%r10, %r11
	jg	.Lvec_done

	jmp	.Lvec_k

.Lvec_done:
	# Fall through to scalar

.Lscalar_k:
	# Scalar part: rax is byte offset, k = rax/8
	# Process remaining k values
	# Convert to k
	shr	$3, %rax            # rax = k

.Lscal_k:
	cmpq	%r14, %rax
	jge	.Lscal_k_end

	# byte offset = 8*rax
	shlq	$3, %rax            # rax = 8*k

	# Load centre
	vmovupd	(%r8, %rax), %ymm0
	# Load i+1
	vmovupd	(%r14, %rax), %ymm1
	# Load i-1
	vmovupd	(%r10, %rax), %ymm2
	# Load j+1
	vmovupd	(%r13, %rax), %ymm3
	# Load j-1
	vmovupd	(%r15, %rax), %ymm4
	# Load k+1
	vmovupd	8(%r8, %rax), %ymm5
	# Load k-1
	vmovupd	-8(%r8, %rax), %ymm6

	# d_i = ymm1 - 2*ymm0 + ymm2
	vsubpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1

	# d_j = ymm3 - 2*ymm0 + ymm4
	vsubpd	%ymm0, %ymm3, %ymm3
	vsubpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3

	# d_k = ymm5 - 2*ymm0 + ymm6
	vsubpd	%ymm0, %ymm5, %ymm5
	vsubpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm6, %ymm5, %ymm5

	# result = 0.125*d_i + 0.125*d_j + 0.125*d_k + ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1

	# Store
	vmovupd	%ymm1, (%r9, %rax)

	# k++
	addq	$8, %rax
	shr	$3, %rax            # back to k units
	jmp	.Lscal_k

.Lscal_k_end:
	# j++
	addq	$1, %r10
	jmp	.Lj_loop

.Lj_loop_end:
	# i++
	addq	$1, %r8
	jmp	.Li_loop

.Li_loop_end:
	# Swap src and dst
	xchgq	%rbx, %rcx

	decq	%r15
	jne	.Lhalf_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section .rodata
	.align 16
.LC0:
	.long	0x3F300000, 0x3F300000, 0x3F300000, 0x3F300000

	.size heat3d, .-heat3d
