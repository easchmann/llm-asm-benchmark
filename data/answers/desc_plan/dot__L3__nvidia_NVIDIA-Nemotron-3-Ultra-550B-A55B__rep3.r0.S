.section .text
.globl dot
.type dot, @function
dot:
    # Arguments: n in RDI, x in RSI, y in RDX
    # Return: dot product in XMM0

    # Compute vector loop count (n/8) and remainder (n%8)
    mov     rax, rdi            # rax = n
    shr     rax, 3              # rax = n / 8
    mov     rcx, rdi
    and     rcx, 7              # rcx = n % 8

    # Zero two 256-bit accumulators
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1

    test    rax, rax
    jz      .Lvec_done

.Lvec_loop:
    # Load 4 doubles from x and y
    vmovupd ymm2, [rsi]
    vmovupd ymm3, [rdx]
    vmulpd  ymm2, ymm2, ymm3    # x[i..i+3] * y[i..i+3]
    vaddpd  ymm0, ymm0, ymm2    # accumulate into ymm0

    # Load next 4 doubles (offset 32 bytes)
    vmovupd ymm2, 32[rsi]
    vmovupd ymm3, 32[rdx]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm1, ymm1, ymm2    # accumulate into ymm1

    add     rsi, 64             # advance x by 8 doubles (64 bytes)
    add     rdx, 64             # advance y by 8 doubles
    dec     rax
    jnz     .Lvec_loop

.Lvec_done:
    # Combine the two accumulators
    vaddpd  ymm0, ymm0, ymm1

    # Horizontal reduction of ymm0 to scalar in xmm0
    vextractf128 xmm1, ymm0, 1  # high 128 bits
    vaddpd       xmm0, xmm0, xmm1
    vhaddpd      xmm0, xmm0, xmm0   # sum the two doubles in xmm0

    # Remainder loop (0-7 elements)
    test    rcx, rcx
    jz      .Lrem_done

.Lrem_loop:
    movsd   xmm1, [rsi]         # load x element
    mulsd   xmm1, [rdx]         # multiply by y element
    addsd   xmm0, xmm1          # accumulate
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Lrem_loop

.Lrem_done:
    ret

.size dot, .-dot
