.section .text
.globl dot
.type dot, @function
dot:
    # RDI = n (long)
    # RSI = x (const double *)
    # RDX = y (const double *)
    # Return: XMM0 = sum

    mov %rdi, %r8              # Save n in R8 for remainder handling

    # Initialize 4 YMM accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Main loop: process 16 elements (4 YMM vectors) per iteration
    mov %rdi, %rcx
    shr $4, %rcx               # RCX = n / 16
    jz .Ltail16

.Lloop16:
    # Load 4 vectors from x and y
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $128, %rsi            # Advance pointers by 16 doubles (128 bytes)
    addq $128, %rdx
    decq %rcx
    jnz .Lloop16

.Ltail16:
    # Handle remainder (n % 16) using bits of original n in R8
    # Check for 8 elements (bit 3)
    testb $8, %r8b
    jz .Ltail8
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $64, %rsi
    addq $64, %rdx

.Ltail8:
    # Check for 4 elements (bit 2)
    testb $4, %r8b
    jz .Ltail4
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    addq $32, %rsi
    addq $32, %rdx

.Ltail4:
    # Check for 2 elements (bit 1) - use XMM registers
    testb $2, %r8b
    jz .Ltail2
    vmovupd (%rsi), %xmm4
    vmovupd (%rdx), %xmm5
    vmulpd %xmm5, %xmm4, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    addq $16, %rsi
    addq $16, %rdx

.Ltail2:
    # Check for 1 element (bit 0) - use scalar SD instructions
    testb $1, %r8b
    jz .Lreduce
    vmovsd (%rsi), %xmm4
    vmovsd (%rdx), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

.Lreduce:
    # Reduce 4 YMM accumulators (YMM0-YMM3) to a single double in XMM0
    # Upper bits of YMM2/YMM3 are zeroed by XMM/SD ops in tail handling
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Horizontal sum of YMM0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits (doubles 2,3)
    vaddpd %xmm1, %xmm0, %xmm0      # Add to low 128 bits (doubles 0,1) -> [0+2, 1+3]
    vhaddpd %xmm0, %xmm0, %xmm0     # [0+2+1+3, 0+2+1+3]
    vhaddpd %xmm0, %xmm0, %xmm0     # [sum, sum, sum, sum]

    vzeroupper                      # Clean upper YMM state for ABI compatibility
    ret

.size dot, .-dot
