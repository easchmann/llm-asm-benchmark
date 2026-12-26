	.file	"spark_cfldt.S"
	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# System V x86-64 calling convention:
#   rdi = n
#   rsi = q
#   xmm0 = dx
#   xmm1 = cfl
#   return in xmm0

spark_cfldt:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp

	# Save arguments
	mov	rbx, rdi          # n
	mov	r12, rsi          # q

	# Save dx and cfl to stack (they're in xmm0, xmm1)
	sub	rsp, 40           # space for dx, cfl, maxrate, temp values
	align rsp, 32
	# Actually, let's be more careful with alignment.
	# Let me redo the stack frame properly.

	# Undo and redo
	add	rsp, 40
	# We need aligned space. Let's just use a fixed aligned region.
	sub	rsp, 32
	# At this point, rsp is 32-byte aligned if it was before (since we pushed 5 regs + rbp = 6 pushes = 48 bytes, which is 8-aligned but maybe not 32-aligned)
	# Let's take a different approach: use local variables on stack with known offsets.

	# Actually, let me start over with a cleaner approach.
	# Pop everything and restart.

	# Let me just be careful. I'll use a 64-byte aligned frame.
	add	rsp, 32
	# Now restore
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	# Now re-setup with proper alignment

	# Re-save
	push	rbp
	mov	rbp, rsp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15

	# rdi=n, rsi=q, xmm0=dx, xmm1=cfl
	mov	rbx, rdi          # n
	mov	r12, rsi          # q

	# Create a 64-byte aligned local area
	mov	r13, rsp
	and	r13, -64
	# Distance from rsp to r13 is at most 63 bytes
	sub	rsp, r13
	# Now rsp is 64-byte aligned
	# Use [rsp+0] = dx (8 bytes)
	# [rsp+8] = cfl (8 bytes)
	# [rsp+16] = maxrate (8 bytes)
	# [rsp+24] = temp1 (8 bytes)
	# [rsp+32] = temp2 (8 bytes)
	# [rsp+40] = temp3 (8 bytes)
	# [rsp+48] = temp4 (8 bytes)

	# Store dx at [rsp+0], cfl at [rsp+8]
	movsd	QWORD PTR [rsp], xmm0
	movsd	QWORD PTR [rsp+8], xmm1

	# Initialize maxrate = 0
	movsd	xmm0, QWORD PTR [rip + .LC0]
	movsd	QWORD PTR [rsp+16], xmm0

	# If n == 0, return DBL_MAX (but n >= 1 per spec, but let's handle it)
	test	rbx, rbx
	jz	.L_no_cells

	# Load 1.0/dx
	movsd	xmm0, QWORD PTR [rsp]      # dx
	movsd	xmm1, QWORD PTR [rip + .LC1]  # 1.0
	divsd	xmm0, xmm1
	# Actually: we want 1/dx. Let me compute that.
	# xmm1 = 1.0, xmm0 = dx, so xmm0 = 1.0/dx if we do xmm1 / xmm0? No:
	# divsd xmm0, xmm1 means xmm0 = xmm0 / xmm1. That's dx/1 = dx. Wrong.
	# We need xmm0 = 1.0 / dx. So: load 1.0 into xmm0, then xmm0 = 1.0/dx:
	# Let me redo.
	movsd	xmm0, QWORD PTR [rsp]      # dx
	movsd	xmm1, QWORD PTR [rip + .LC1]  # 1.0
	movsd	xmm2, xmm0                 # save dx temporarily
	divsd	xmm0, xmm1                 # xmm0 = dx / 1.0 = dx ... still wrong order

	# Let me think: to compute 1.0 / dx:
	# Load 1.0 into one register, load dx into another, then divide 1.0 by dx.
	# divsd src, dst: dst = dst / src
	# So if I want 1.0 / dx: dst=1.0, src=dx => 1.0/dx
	# movsd xmm0, [rip+.LC1]  # xmm0 = 1.0
	# movsd xmm1, [rsp]        # xmm1 = dx
	# divsd xmm1, xmm0         # xmm0 = 1.0 / dx
	# Let me restart this section cleanly.

	# I'll reload and compute inv_dx properly
	movsd	xmm0, QWORD PTR [rip + .LC1]   # xmm0 = 1.0
	movsd	xmm1, QWORD PTR [rsp]           # xmm1 = dx
	divsd	xmm1, xmm0                       # xmm0 = 1.0 / dx
	movsd	QWORD PTR [rsp+24], xmm0         # store inv_dx

	# Loop: i = 0 to n-1
	# We'll iterate over cells. Each cell is 7 doubles = 56 bytes.
	# q + i*56 gives start of cell i.
	# density   = [q + i*56 + 0]
	# x-vel     = [q + i*56 + 8]
	# y-vel     = [q + i*56 + 16]  (not used)
	# z-vel     = [q + i*56 + 24]  (not used)
	# pressure  = [q + i*56 + 32]
	# gamma     = [q + i*56 + 40]
	# energy    = [q + i*56 + 48]  (not used)

	mov	r14, 0                  # i = 0
.L_loop:
	cmp	r14, rbx
	je	.L_done_loop

	# base = q + r14 * 56
	lea	r15, [r12 + r14*56]

	# Load values
	movsd	xmm0, QWORD PTR [r15]        # density (rho)
	movsd	xmm1, QWORD PTR [r15+8]      # x-velocity (u)
	movsd	xmm2, QWORD PTR [r15+32]     # pressure (p)
	movsd	xmm3, QWORD PTR [r15+40]     # gamma

	# Compute |u|
	# Use XOR with sign bit mask or use absolute value via AND with 0x7FFFFFFFFFFFFFFF
	movsd	xmm4, QWORD PTR [rip + .LC2]  # mask: 0x7FFFFFFFFFFFFFFF
	andpd	xmm1, xmm4                     # xmm1 = |u|

	# Compute gamma * p
	mulsd	xmm3, xmm2                     # xmm3 = gamma * p

	# Compute (gamma * p) / rho
	divsd	xmm3, xmm0                     # xmm3 = gamma*p/rho

	# Compute sqrt(gamma*p/rho)
	sqrtsd	xmm3, xmm3                    # xmm3 = sqrt(gamma*p/rho)

	# rate = (|u| + sqrt(...)) * inv_dx
	addsd	xmm3, xmm1                     # xmm3 = |u| + sqrt(...)
	movsd	xmm4, QWORD PTR [rsp+24]       # inv_dx
	mulsd	xmm3, xmm4                     # rate = (...)* inv_dx

	# Compare rate > maxrate
	movsd	xmm4, QWORD PTR [rsp+16]       # current maxrate
	# Compare xmm3 (rate) > xmm4 (maxrate)
	# Use comisd which sets flags
	comisd	xmm3, xmm4
	jbe	.L_not_bigger

	# rate > maxrate, update
	movsd	QWORD PTR [rsp+16], xmm3

.L_not_bigger:
	inc	r14
	jmp	.L_loop

.L_done_loop:
	# Check if maxrate != 0
	movsd	xmm0, QWORD PTR [rsp+16]
	ucomisd	xmm0, QWORD PTR [rip + .LC0]  # compare with 0.0
	jbe	.L_maxrate_zero  # if maxrate <= 0, go to zero case
	# Actually ucomisd: sets CF=1 if unordered, ZF=1 if equal, PF=1 if unordered.
	# If maxrate == 0, ZF=1. If maxrate < 0 (shouldn't happen), CF=1, ZF=0.
	# We want to check if maxrate == 0.
	# Let me use a cleaner check.

	# Reload and check
	movsd	xmm0, QWORD PTR [rsp+16]
	ucomisd	xmm0, QWORD PTR [rip + .LC0]
	test	al, al
	jz	.L_maxrate_zero   # ZF=1 means equal (or unordered, but maxrate should be >= 0)

	# maxrate != 0, return cfl / maxrate
	movsd	xmm1, QWORD PTR [rsp+8]         # cfl
	movsd	xmm2, QWORD PTR [rsp+16]        # maxrate
	divsd	xmm2, xmm1                       # xmm1 = cfl / maxrate
	movsd	xmm0, xmm1
	jmp	.L_cleanup

.L_maxrate_zero:
	# Return DBL_MAX
	movsd	xmm0, QWORD PTR [rip + .LC3]    # DBL_MAX

.L_no_cells:
	# If n == 0 (shouldn't happen), also return DBL_MAX
	# But we jumped here before computing anything. Let's handle it.
	movsd	xmm0, QWORD PTR [rip + .LC3]    # DBL_MAX
	jmp	.L_cleanup

.L_cleanup:
	# Restore stack pointer
	# We had: push rbp, then 5 more pushes, then aligned rsp down to 64-byte boundary
	# So: mov rsp to r13 (the aligned value), then restore from r13
	mov	rsp, r13
	# Pop the 5 regs + rbp
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret

	.align 8
.LC0:
	.double	0.0
.LC1:
	.double	1.0
.LC2:
	.quad	0x7FFFFFFFFFFFFFFF
.LC3:
	.double	1.7976931348623157e+308  # DBL_MAX

	.size	spark_cfldt, .-spark_cfldt
	.section .note.GNU-stack,"",@progbits
