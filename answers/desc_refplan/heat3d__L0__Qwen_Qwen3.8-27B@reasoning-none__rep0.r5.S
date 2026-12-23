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

	# Vector part: process 4 doubles at a time
	# k starts at 1, need k+3 <= n-2, i.e., k <= n-5
	# Check if n >= 6 for at least one vector iteration
	cmpq	$6, %rsi
	jl	.Lscalar_k

	# Precompute end of vector k range in byte offsets
	# We can do vector while current_byte_offset + 24 <= (n-2)*8
	# (n-2)*8 = r14*8
	leaq	(, %r14, 8), %r11  # r11 = (n-2)*8

.Lvec_k:
	# Check if we can do another vector iteration
	# rax + 24 <= r11
	leaq	24(%rax), %r10
	cmpq	%r11, %r10
	jg	.Lvec_done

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

	jmp	.Lvec_k

.Lvec_done:
	# Fall through to scalar

.Lscalar_k:
	# rax is byte offset. Convert to k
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
