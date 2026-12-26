.section .text
.globl dot
.type dot, @function

# double dot(long n, const double *x, const double *y)
# System V AMD64 ABI: rdi=n, rsi=x, rdx=y, return in xmm0

dot:
    # Save n in r11
    movq %rdi, %r11

    # If n == 0, return 0 (though spec requires n >= 1, keep safe)
    testq %rdi, %rdi
    jz .Lzero

    # Initialize accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # acc0
    vxorpd %ymm1, %ymm1, %ymm1   # acc1
    vxorpd %ymm2, %ymm2, %ymm2   # acc2
    vxorpd %ymm3, %ymm3, %ymm3   # acc3

    # count16 = n / 16, remainder16 = n % 16
    movq %rdi, %rcx
    shrq $4, %rcx                # rcx = number of 16-element blocks
    movq %rdi, %r8
    andq $15, %r8                # r8 = remainder after 16-blocks (0..15)

    # If count16 > 0, process blocks of 16 (unrolled 4x4)
    testq %rcx, %rcx
    jz .Lskip16

    xorl %eax, %eax              # element offset = 0
.Lloop16:
    # Chunk 0 (elements 0..3)
    vmovupd 0(%rsi, %rax, 8), %ymm4
    vmovupd 0(%rdx, %rax, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    # Chunk 1 (elements 4..7)
    vmovupd 32(%rsi, %rax, 8), %ymm4
    vmovupd 32(%rdx, %rax, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    # Chunk 2 (elements 8..11)
    vmovupd 64(%rsi, %rax, 8), %ymm4
    vmovupd 64(%rdx, %rax, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    # Chunk 3 (elements 12..15)
    vmovupd 96(%rsi, %rax, 8), %ymm4
    vmovupd 96(%rdx, %rax, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $16, %rax               # move to next 16 elements
    decq %rcx
    jnz .Lloop16

.Lskip16:
    # count4 = (remainder16) / 4
    movq %r8, %rcx
    shrq $2, %rcx                # rcx = number of 4-element blocks
    testq %rcx, %rcx
    jz .Lskip4

.Lloop4:
    vmovupd 0(%rsi, %rax, 8), %ymm4
    vmovupd 0(%rdx, %rax, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $4, %rax
    decq %rcx
    jnz .Lloop4

.Lskip4:
    # Combine the four accumulators into one vector
    vaddpd %ymm1, %ymm0, %ymm0   # ymm0 = acc0+acc1
    vaddpd %ymm3, %ymm2, %ymm2   # ymm2 = acc2+acc3
    vaddpd %ymm2, %ymm0, %ymm0   # ymm0 = sum of all four

    # Horizontal reduction of ymm0 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = low2 + high2
    vpermilpd $0b01, %xmm0, %xmm1 # swap the two doubles
    vaddsd %xmm1, %xmm0, %xmm0   # xmm0[0] = total from vector loops

    # Handle remaining scalar elements (0..3)
    movq %r11, %rcx
    subq %rax, %rcx              # remaining = n - processed
    testq %rcx, %rcx
    jz .Ldone

.Lscalar:
    movsd 0(%rsi, %rax, 8), %xmm4
    movsd 0(%rdx, %rax, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0
    incq %rax
    decq %rcx
    jnz .Lscalar

.Ldone:
    vzeroupper                   # Avoid AVX-SSE transition penalty
    ret

.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.section .note.GNU-stack,"",@progbits
