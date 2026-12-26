	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    pushq %r12
    pushq %r13

    movq %rsi, %r12              # r12 = x
    movq %rdi, %r13              # r13 = n
    movl %edi, %eax              # eax = n
    andl $3, %eax                # eax = n % 4 (remainder)
    shrl $2, %rdi                # rdi = n / 4 (number of 4-element groups)

    # Initialize accumulators
    vpxor %ymm4, %ymm4, %ymm4   # ymm4 = 0.0 (SIMD accumulator)
    xorpd %xmm1, %xmm1          # xmm1 = 0.0 (scalar tail accumulator)

    # Pointer to start of SIMD region (skip the remainder elements)
    leaq (%r12, %rax, 8), %rsi

    # Main SIMD loop: process 4 doubles per iteration
.Lmain_loop:
    jbe .Lmain_done

    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm4, %ymm4

    addq $32, %rsi
    decq %rdi
    jmp .Lmain_loop

.Lmain_done:
    # Horizontally sum ymm4 into xmm0
    vextractf128 $0, %ymm4, %xmm0    # xmm0 = [s0, s1]
    vextractf128 $1, %ymm4, %xmm2    # xmm2 = [s2, s3]
    addpd %xmm2, %xmm0              # xmm0 = [s0+s2, s1+s3]
    movhlps %xmm0, %xmm2            # xmm2[0] = s0+s2
    addsd %xmm2, %xmm0              # xmm0[0] = s0+s1+s2+s3

    vzeroupper

    # Process scalar tail (first rax elements)
    testl %eax, %eax
    jz .Lsqrt

    movsd (%r12), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    decl %eax
    jz .Ladd_tail

    movsd 8(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    decl %eax
    jz .Ladd_tail

    movsd 16(%r12), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1

.Ladd_tail:
    addsd %xmm1, %xmm0

.Lsqrt:
    sqrtsd %xmm0, %xmm0

    popq %r13
    popq %r12
    ret

	.size nrm2, .-nrm2
