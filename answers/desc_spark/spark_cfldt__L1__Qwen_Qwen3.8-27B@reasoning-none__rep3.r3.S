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

	# Allocate 64-byte aligned local area
	# We need space for: dx, cfl, maxrate, inv_dx
	# Allocate 32 bytes for our data, plus alignment slack
	mov	r13, rsp
	and	r13, -64           # align rsp down to 64-byte boundary
	mov	rsp, r13
	# Now rsp is 64-byte aligned. We have at least 64 bytes of space.

	# Store dx and cfl
	movsd	QWORD PTR [rsp+0], xmm0        # dx
	movsd	QWORD PTR [rsp+8], xmm1        # cfl

	# Initialize maxrate = 0.0
	movsd	xmm0, QWORD PTR [rip + .LC0]
	movsd	QWORD PTR [rsp+16], xmm0

	# If n == 0, return DBL_MAX
	test	rbx, rbx
	jz	.L_no_cells

	# Compute inv_dx = 1.0 / dx
	movsd	xmm0, QWORD PTR [rip + .LC1]   # xmm0 = 1.0
	movsd	xmm1, QWORD PTR [rsp+0]        # xmm1 = dx
	divsd	xmm0, xmm1                      # xmm0 = 1.0 / dx
	movsd	QWORD PTR [rsp+24], xmm0         # store inv_dx

	# Loop: i = 0 to n-1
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
	comisd	xmm3, xmm4
	jbe	.L_not_bigger

	# rate > maxrate, update
	movsd	QWORD PTR [rsp+16], xmm3

.L_not_bigger:
	inc	r14
	jmp	.L_loop

.L_done_loop:
	# Check if maxrate == 0
	movsd	xmm0, QWORD PTR [rsp+16]
	ucomisd	xmm0, QWORD PTR [rip + .LC0]
	test	al, al
	jz	.L_maxrate_zero

	# maxrate != 0, return cfl / maxrate
	movsd	xmm1, QWORD PTR [rsp+8]         # cfl
	movsd	xmm2, QWORD PTR [rsp+16]        # maxrate
	divsd	xmm1, xmm2                       # xmm1 = cfl / maxrate
	movsd	xmm0, xmm1
	jmp	.L_cleanup

.L_maxrate_zero:
	# Return DBL_MAX
	movsd	xmm0, QWORD PTR [rip + .LC3]    # DBL_MAX
	jmp	.L_cleanup

.L_no_cells:
	movsd	xmm0, QWORD PTR [rip + .LC3]    # DBL_MAX
	jmp	.L_cleanup

.L_cleanup:
	# Restore stack pointer to original value before alignment
	# We saved original rsp in r13 before aligning
	mov	rsp, r13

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
	.double	1.7976931348623157e+308

	.size	spark_cfldt, .-spark_cfldt
	.section .note.GNU-stack,"",@progbits
