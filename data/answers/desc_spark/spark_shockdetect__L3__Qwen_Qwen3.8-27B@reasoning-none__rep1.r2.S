	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

	.align 16
spark_shockdetect:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	# Save arguments
	mov	%rdi, %r12          # n
	mov	%rsi, %r13          # q
	mov	%rdx, %r14          # shock
	# xmm0 holds tiny, save it
	sub	$16, %rsp
	movq	%xmm0, (%rsp)      # save tiny on stack (16-byte aligned)

	# Constants
	# Use a data section for constants to avoid imm64 issues with movsd
	# Actually, we can use movsd with a memory operand, but loading an immediate double
	# requires a memory reference. Let's use .quad in a read-only data section or
	# compute them.
	# Alternatively, we can store them on the stack or use a local data section.
	# For simplicity and correctness, let's define constants in a data section.

	# For now, let's just put them in a local data block or use stack.
	# Since we need 0.5, -0.1, and sign mask, let's put them in a .rodata section
	# or just compute them.
	# Actually, the issue is that `movsd $0.5, mem` is not valid syntax in AT&T.
	# You need to use `movq` with a 64-bit integer constant that represents the double,
	# or use a memory reference.
	
	# Let's define the constants in a .rodata section.
	# But since this is a single file, we can add a data section.
	
	# Alternative: Compute 0.5 and -0.1 using instructions.
	# 0.5 = 1.0 / 2.0
	# -0.1 = -0.1 (harder)
	
	# Let's use a different approach: store the constants in a local data section
	# or just hardcode them using movaps/movsd from memory.
	
	# Since the previous approach failed, let's use a .rodata section for constants.

	# Actually, let me just put them on the stack properly.
	# We'll use 8 bytes for each constant.
	
	# Stack layout (growing down):
	# rsp+0: tiny
	# rsp+8: 0.5
	# rsp+16: -0.1
	# rsp+24: sign mask
	
	# We already have tiny at (%rsp). Let's add the others.
	sub	$24, %rsp            # space for 0.5, -0.1, and sign mask

	# Store 0.5 as a double. 0.5 = 0x3FE0000000000000
	movq	$0x3FE0000000000000, 8(%rsp)     # 0.5
	# Store -0.1 as a double. -0.1 = -0.1
	# 0.1 in binary: 0x3FB999999999999A
	# -0.1: 0xBFB999999999999A
	movq	$0xBFB999999999999A, 16(%rsp)    # -0.1
	# Sign mask: 0x7FFFFFFFFFFFFFFF
	movq	$0x7FFFFFFFFFFFFFFF, 24(%rsp)   # sign mask

	# Now let's redo the main loop with correct addressing
	mov	$0, %r15            # i
	mov	%r12, %rbx          # n

.Lstart:
	cmp	%rbx, %r15
	je	.Lend

	# Compute base address for cell (i-1) in q: q + 7*i
	# Cell i-1 starts at index i in the array (since cell -1 is index 0, cell i-1 is index i)
	# So address = q + i * 7 * 8 = q + i * 56
	mov	%r15, %rax
	leaq	(,%rax,8), %rax
	imul	$7, %rax
	add	%r13, %rax          # rax = &q[7*i] = start of cell i-1

	# Cell i-1: offset 0
	# Cell i:   offset 56 (7*8)
	# Cell i+1: offset 112 (14*8)

	# Load densities: cell i-1 at +0, cell i at +56, cell i+1 at +112
	movsd	(%rax), %xmm0        # dens_im1
	movsd	56(%rax), %xmm1       # dens_i
	movsd	112(%rax), %xmm2      # dens_ip1

	# Load tiny
	movsd	(%rsp), %xmm3       # tiny

	# Compute dens_safe for each cell
	mov	%xmm0, %xmm4
	comisd	%xmm3, %xmm0
	jnb	.Ld0ok
	mov	%xmm3, %xmm4
.Ld0ok:

	mov	%xmm1, %xmm5
	comisd	%xmm3, %xmm1
	jnb	.Ld1ok
	mov	%xmm3, %xmm5
.Ld1ok:

	mov	%xmm2, %xmm6
	comisd	%xmm3, %xmm2
	jnb	.Ld2ok
	mov	%xmm3, %xmm6
.Ld2ok:

	# Load gammas: cell i-1 at +40, cell i at +104, cell i+1 at +160
	movsd	40(%rax), %xmm7       # gamma_im1
	movsd	104(%rax), %xmm8      # gamma_i
	movsd	160(%rax), %xmm9      # gamma_ip1

	# Load pressures: cell i-1 at +32, cell i at +96, cell i+1 at +152
	movsd	32(%rax), %xmm10      # p_im1
	movsd	96(%rax), %xmm11      # p_i
	movsd	152(%rax), %xmm12     # p_ip1

	# Compute min pressure
	mov	%xmm10, %xmm13
	comisd	%xmm11, %xmm10
	jl	.Lm1
	mov	%xmm11, %xmm13
.Lm1:
	comisd	%xmm12, %xmm13
	jl	.Lm2
	mov	%xmm12, %xmm13
.Lm2:
	# xmm13 = min_p

	# Condition 1: |p_ip1 - p_im1| / 2 >= 0.5 * min_p
	subsd	%xmm10, %xmm12        # p_ip1 - p_im1
	# Take absolute value using sign mask
	movq	24(%rsp), %xmm14
	andpd	%xmm14, %xmm12        # clear sign bit -> abs
	mulsd	8(%rsp), %xmm12      # |diff| * 0.5

	mov	%xmm13, %xmm15
	mulsd	8(%rsp), %xmm15      # min_p * 0.5

	comisd	%xmm15, %xmm12
	jb	.Lfail                   # if |diff|*0.5 < min_p*0.5, fail
	jp	.Lfail                   # if unordered, fail

	# Compute sound speeds: ss = sqrt(gamma * p / dens_safe)
	mov	%xmm7, %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm4, %xmm0
	sqrtsd	%xmm0, %xmm0          # ss_im1

	mov	%xmm8, %xmm1
	mulsd	%xmm11, %xmm1
	divsd	%xmm5, %xmm1
	sqrtsd	%xmm1, %xmm1          # ss_i

	mov	%xmm9, %xmm2
	mulsd	%xmm12, %xmm2
	divsd	%xmm6, %xmm2
	sqrtsd	%xmm2, %xmm2          # ss_ip1

	# Min sound speed
	mov	%xmm0, %xmm3
	comisd	%xmm1, %xmm0
	jl	.Ls1
	mov	%xmm1, %xmm3
.Ls1:
	comisd	%xmm2, %xmm3
	jl	.Ls2
	mov	%xmm2, %xmm3
.Ls2:
	# xmm3 = min_ss

	# Condition 2: (u_ip1 - u_im1) / 2 <= -0.1 * min_ss
	movsd	8(%rax), %xmm0         # u_im1
	movsd	120(%rax), %xmm1       # u_ip1
	subsd	%xmm0, %xmm1           # u_ip1 - u_im1
	mulsd	8(%rsp), %xmm1        # (u_ip1 - u_im1) / 2

	movsd	16(%rsp), %xmm2       # -0.1
	mulsd	%xmm3, %xmm2           # -0.1 * min_ss

	comisd	%xmm2, %xmm1
	jbe	.Lpass                   # if (u_ip1-u_im1)/2 <= -0.1*min_ss, pass
	jp	.Lfail                   # if unordered, fail

.Lpass:
	movq	$1, (%r14, %r15, 8)
	jmp	.Lnext

.Lfail:
	movq	$0, (%r14, %r15, 8)

.Lnext:
	inc	%r15
	jmp	.Lstart

.Lend:
	add	$40, %rsp               # 16 (tiny) + 24 (constants) = 40
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect
