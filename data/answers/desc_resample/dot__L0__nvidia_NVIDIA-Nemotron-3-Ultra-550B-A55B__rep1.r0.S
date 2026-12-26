.section .text
.globl dot
.type dot, @function
dot:
    # RDI = n (long)
    # RSI = x (const double *)
    # RDX = y (const double *)
    # Return value in XMM0

    mov %rdi, %rcx            # Save n in RCX (volatile)
    test %rdi, %rdi
    jz .Lreturn_zero          # Handle n=0 defensively

    # Zero 4 YMM accumulators (YMM10-YMM13)
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11
    vxorpd %ymm12, %ymm12, %ymm12
    vxorpd %ymm13, %ymm13, %ymm13

    # Vector loop: process 16 doubles (4 YMM) per iteration
    mov %rdi, %rax
    shr $4, %rax              # RAX = n / 16
    jz .Lhsum                 # Skip vector loop if n < 16

.p2align 4
.Lvector_loop:
    # Load 4 YMM registers from x (RSI) and y (RDX)
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd 64(%rsi), %ymm2
    vmovupd 96(%rsi), %ymm3

    vmovupd (%rdx), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmovupd 64(%rdx), %ymm6
    vmovupd 96(%rdx), %ymm7

    # Multiply x * y
    vmulpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm7, %ymm3, %ymm3

    # Accumulate
    vaddpd %ymm0, %ymm10, %ymm10
    vaddpd %ymm1, %ymm11, %ymm11
    vaddpd %ymm2, %ymm12, %ymm12
    vaddpd %ymm3, %ymm13, %ymm13

    add $128, %rsi            # Advance pointers by 16 * 8 bytes
    add $128, %rdx
    dec %rax
    jnz .Lvector_loop

.Lhsum:
    # Horizontal sum of 4 YMM accumulators into XMM0
    # Reduce each YMM (4 doubles) to XMM (2 doubles)
    vextractf128 $1, %ymm10, %xmm1
    vaddpd %xmm1, %xmm10, %xmm10
    vextractf128 $1, %ymm11, %xmm1
    vaddpd %xmm1, %xmm11, %xmm11
    vextractf128 $1, %ymm12, %xmm1
    vaddpd %xmm1, %xmm12, %xmm12
    vextractf128 $1, %ymm13, %xmm1
    vaddpd %xmm1, %xmm13, %xmm13

    # Sum the 4 partial XMM registers
    vaddpd %xmm11, %xmm10, %xmm10
    vaddpd %xmm12, %xmm10, %xmm10
    vaddpd %xmm13, %xmm10, %xmm10

    # Horizontal add within XMM0 (2 doubles -> 1 double)
    vhaddpd %xmm10, %xmm10, %xmm10
    vhaddpd %xmm10, %xmm10, %xmm10
    # Result now in low 64 bits of XMM0

    # Scalar remainder loop for remaining (n % 16) elements
    mov %rcx, %rax            # Original n
    and $15, %rax             # Remainder count
    jz .Lreturn               # No remainder

    mov %rax, %rcx            # Use RCX as loop counter
.Lscalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lscalar_loop

.Lreturn:
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
