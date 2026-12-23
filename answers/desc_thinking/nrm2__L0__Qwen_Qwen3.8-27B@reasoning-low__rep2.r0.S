	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    push r12
    push r13

    mov r12, rsi              # r12 = x
    mov r13, rdi              # r13 = n
    shr rdi, 2                # rdi = n / 4 (number of 4-element groups)
    and rax, r13, 3          # rax = n % 4 (remainder)

    # Initialize accumulators
    vpxor ymm4, ymm4, ymm4   # ymm4 = 0.0 (SIMD accumulator)
    xorpd xmm1, xmm1          # xmm1 = 0.0 (scalar tail accumulator)

    # Pointer to start of SIMD region (skip the remainder elements)
    lea rsi, [r12 + rax*8]

    # Main SIMD loop: process 4 doubles per iteration
.Lmain_loop:
    jbe .Lmain_done

    vmovupd ymm1, (rsi)
    vmulpd ymm1, ymm1, ymm1
    vaddpd ymm4, ymm4, ymm1

    add rsi, 32
    dec rdi
    jmp .Lmain_loop

.Lmain_done:
    # Horizontally sum ymm4 into xmm0
    vextractf128 xmm0, ymm4, 0    # xmm0 = [s0, s1]
    vextractf128 xmm2, ymm4, 1    # xmm2 = [s2, s3]
    addpd xmm0, xmm2              # xmm0 = [s0+s2, s1+s3]
    movhlps xmm2, xmm0            # xmm2[0] = s0+s2
    addsd xmm0, xmm2              # xmm0[0] = s0+s1+s2+s3

    vzeroupper

    # Process scalar tail (first rax elements)
    test rax, rax
    jz .Lsqrt

    movsd xmm2, (r12)
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    dec rax
    jz .Ladd_tail

    movsd xmm2, 8(r12)
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    dec rax
    jz .Ladd_tail

    movsd xmm2, 16(r12)
    mulsd xmm2, xmm2
    addsd xmm1, xmm2

.Ladd_tail:
    addsd xmm0, xmm1

.Lsqrt:
    sqrtsd xmm0, xmm0

    pop r13
    pop r12
    ret

	.size nrm2, .-nrm2
