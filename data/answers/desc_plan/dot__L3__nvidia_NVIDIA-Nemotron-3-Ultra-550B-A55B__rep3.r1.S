.section .text
.globl dot
.type dot, @function
dot:
    # Arguments: n in %rdi, x in %rsi, y in %rdx
    # Return: dot product in %xmm0

    # Compute vector loop count (n/8) and remainder (n%8)
    movq    %rdi, %rax            # %rax = n
    shrq    $3, %rax              # %rax = n / 8
    movq    %rdi, %rcx
    andq    $7, %rcx              # %rcx = n % 8

    # Zero two 256-bit accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    testq   %rax, %rax
    jz      .Lvec_done

.Lvec_loop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2    # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm2, %ymm0, %ymm0    # accumulate into ymm0

    # Load next 4 doubles (offset 32 bytes)
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1    # accumulate into ymm1

    addq    $64, %rsi             # advance x by 8 doubles (64 bytes)
    addq    $64, %rdx             # advance y by 8 doubles
    decq    %rax
    jnz     .Lvec_loop

.Lvec_done:
    # Combine the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal reduction of ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0   # sum the two doubles in xmm0

    # Remainder loop (0-7 elements)
    testq   %rcx, %rcx
    jz      .Lrem_done

.Lrem_loop:
    movsd   (%rsi), %xmm1         # load x element
    mulsd   (%rdx), %xmm1         # multiply by y element
    addsd   %xmm1, %xmm0          # accumulate
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lrem_loop

.Lrem_done:
    ret

.size dot, .-dot
