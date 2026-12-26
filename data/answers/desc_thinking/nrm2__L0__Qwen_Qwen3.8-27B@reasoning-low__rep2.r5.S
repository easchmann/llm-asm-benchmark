	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    # Arguments: rdi = n, rsi = x
    # Returns: xmm0

    pushq %rbx
    pushq %r12

    movq %rsi, %r12          # r12 = x (current pointer, advances)

    # Compute SIMD iteration count and remainder
    movq %rdi, %rbx
    andq $3, %rbx            # rbx = n % 4
    shrq $2, %rdi            # rdi = n / 4

    # Initialize accumulators
    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0 (SIMD accumulator)
    xorpd %xmm1, %xmm1          # xmm1 = 0 (scalar accumulator)

    # SIMD loop: process 4 doubles per iteration
.Lsimd_loop:
    jbe .Lsimd_done
    vmovupd (%r12), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %r12
    decq %rdi
    jmp .Lsimd_loop

.Lsimd_done:
    # Horizontal sum of ymm0 into xmm2
    vextractf128 $0, %ymm0, %xmm2
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    movhlps %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vzeroupper

    # Scalar tail: process remaining rbx elements
.Ltail:
    testq %rbx, %rbx
    jz .Ldone_tail
    movsd (%r12), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    addq $8, %r12
    decq %rbx
    jmp .Ltail

.Ldone_tail:
    # Combine SIMD and scalar sums, then sqrt
    vaddsd %xmm1, %xmm2, %xmm2
    sqrtsd %xmm2, %xmm0

    popq %r12
    popq %rbx
    ret

	.size nrm2, .-nrm2
