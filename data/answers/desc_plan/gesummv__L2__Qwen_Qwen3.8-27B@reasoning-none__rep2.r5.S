	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Arguments (System V x86-64):
	# %rdi   = n
	# %xmm0  = alpha
	# %xmm1  = beta
	# %rdx   = A
	# %rcx   = B
	# %r8    = tmp (unused)
	# %r9    = x
	# 8(%rsp) = y

	# Save callee-saved registers
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11

	# Save alpha and beta to the stack so we can use xmm0/xmm1 for accumulation
	# Current stack layout after pushes:
	# rsp+0: rbx
	# rsp+8: r12
	# rsp+16: r13
	# rsp+24: r14
	# rsp+32: r15
	# rsp+40: r11
	# rsp+48: alpha
	# rsp+56: beta
	movq    16(%rsp), %rax         # Save return address? No, we are below it.
	# Let's just use the current rsp.
	# After 6 pushes, rsp is aligned to 16 bytes (since entry was 16-byte aligned mod 16 before push, push makes it 8 mod 16, 6 pushes = 48 bytes, so rsp is 16-byte aligned again).
	# We can store alpha/beta at (%rsp) and 8(%rsp).
	movapd  %xmm0, 0(%rsp)        # Save alpha
	movapd  %xmm1, 8(%rsp)        # Save beta

	# Setup pointers and counts
	movq    %rdi, %r12              # r12 = n
	movq    %rdx, %r13              # r13 = A base
	movq    %rcx, %r14              # r14 = B base
	movq    %r9,  %r15              # r15 = x base
	movq    24(%rsp), %rbx           # rbx = y base (original y pointer was at 8(%rsp) + 16 bytes of saved regs? No.)
	
	# Let's re-calculate stack offsets.
	# Entry: rsp points to return address. y is at 8(%rsp) relative to entry.
	# We pushed 6 registers (48 bytes).
	# So current rsp = entry_rsp - 48.
	# y is at entry_rsp + 8 = current_rsp + 48 + 8 = current_rsp + 56.
	movq    56(%rsp), %rbx          # rbx = y base

	# Outer loop counter
	movq    $0, %r11                # r11 = i

.Louter_loop:
	cmpq    %r12, %r11
	jge     .Ldone

	# Initialize accumulators for A (ymm0-ymm3) and B (ymm4-ymm7)
	vxorpd  %ymm0, %ymm0, %ymm0
	vxorpd  %ymm1, %ymm1, %ymm1
	vxorpd  %ymm2, %ymm2, %ymm2
	vxorpd  %ymm3, %ymm3, %ymm3
	vxorpd  %ymm4, %ymm4, %ymm4
	vxorpd  %ymm5, %ymm5, %ymm5
	vxorpd  %ymm6, %ymm6, %ymm6
	vxorpd  %ymm7, %ymm7, %ymm7

	# Setup pointers for this row
	movq    %r13, %rax              # rax = current A row pointer
	movq    %r14, %rcx              # rcx = current B row pointer
	movq    %r15, %rsi              # rsi = x pointer
	movq    %rbx, %r8               # r8  = current y element pointer

	# Compute number of 16-element blocks
	movq    %r12, %r10
	shr     $4, %r10                # r10 = n / 16

.Linner_loop:
	cmpq    $0, %r10
	je      .Lscalar_loop

	# Load 4 chunks of A (16 doubles = 128 bytes)
	vmovupd 0(%rax),  %ymm8
	vmovupd 32(%rax), %ymm9
	vmovupd 64(%rax), %ymm10
	vmovupd 96(%rax), %ymm11

	# Load 4 chunks of X (16 doubles = 128 bytes)
	vmovupd 0(%rsi),  %ymm12
	vmovupd 32(%rsi), %ymm13
	vmovupd 64(%rsi), %ymm14
	vmovupd 96(%rsi), %ymm15

	# FMA for A: ymm0..3 += A * X
	vfmadd213pd %ymm8,  %ymm12, %ymm0
	vfmadd213pd %ymm9,  %ymm13, %ymm1
	vfmadd213pd %ymm10, %ymm14, %ymm2
	vfmadd213pd %ymm11, %ymm15, %ymm3

	# Load 4 chunks of B (16 doubles = 128 bytes)
	vmovupd 0(%rcx),  %ymm8
	vmovupd 32(%rcx), %ymm9
	vmovupd 64(%rcx), %ymm10
	vmovupd 96(%rcx), %ymm11

	# FMA for B: ymm4..7 += B * X
	vfmadd213pd %ymm8,  %ymm12, %ymm4
	vfmadd213pd %ymm9,  %ymm13, %ymm5
	vfmadd213pd %ymm10, %ymm14, %ymm6
	vfmadd213pd %ymm11, %ymm15, %ymm7

	# Advance pointers
	addq    $128, %rax
	addq    $128, %rcx
	addq    $128, %rsi
	decq    %r10
	jmp     .Linner_loop

.Lscalar_loop:
	# Handle remainder (n % 16 elements)
	movq    %r12, %r10
	andq    $15, %r10               # r10 = n % 16

.Lscalar_body:
	cmpq    $0, %r10
	je      .Lreduce

	# Load scalar A, B, X
	movsd   0(%rax), %xmm8         # xmm8 = A[i]
	movsd   0(%rcx), %xmm9         # xmm9 = B[i]
	movsd   0(%rsi), %xmm10        # xmm10 = X[i]

	# Calculate products
	mulsd   %xmm10, %xmm8          # xmm8 = A*X
	mulsd   %xmm10, %xmm9          # xmm9 = B*X

	# Add to accumulator element 0
	addsd   %xmm8, %xmm0           # ymm0[0] += A*X
	addsd   %xmm9, %xmm4           # ymm4[0] += B*X

	addq    $8, %rax
	addq    $8, %rcx
	addq    $8, %rsi
	decq    %r10
	jmp     .Lscalar_body

.Lreduce:
	# Reduce A accumulators (ymm0-ymm3) to scalar in xmm0
	addpd   %ymm1, %ymm0
	addpd   %ymm2, %ymm0
	addpd   %ymm3, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	addpd   %xmm1, %xmm0
	movapd  %xmm0, %xmm1
	shufpd  $0x1, %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	# xmm0[0] = sum_A

	# Reduce B accumulators (ymm4-ymm7) to scalar in xmm4
	addpd   %ymm5, %ymm4
	addpd   %ymm6, %ymm4
	addpd   %ymm7, %ymm4
	vextractf128 $1, %ymm4, %xmm5
	addpd   %xmm5, %xmm4
	movapd  %xmm4, %xmm5
	shufpd  $0x1, %xmm5, %xmm5
	addsd   %xmm5, %xmm4
	# xmm4[0] = sum_B

	# Load alpha and beta from stack
	movapd  0(%rsp), %xmm10        # alpha
	movapd  8(%rsp), %xmm11        # beta

	# Compute y[i] = alpha * sum_A + beta * sum_B
	mulsd   %xmm0, %xmm10          # xmm10 = alpha * sum_A
	mulsd   %xmm4, %xmm11          # xmm11 = beta * sum_B
	addsd   %xmm10, %xmm11         # xmm11 = result

	# Store to y
	movsd   %xmm11, 0(%r8)

	# Advance to next row
	addq    %r12, %r13              # A base += n
	addq    %r12, %r14              # B base += n
	addq    $8, %rbx                # y base += 1 double
	incq    %r11                    # i++
	jmp     .Louter_loop

.Ldone:
	vzeroupper
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size gesummv, .-gesummv
