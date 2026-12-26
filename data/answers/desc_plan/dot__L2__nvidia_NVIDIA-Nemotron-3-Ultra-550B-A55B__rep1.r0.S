.section .text
.globl dot
.type dot, @function
dot:
    # RDI = n, RSI = x, RDX = y
    # Return value in XMM0

    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (vector loop count)
    vxorpd  %ymm0, %ymm0, %ymm0   # zero accumulator (ymm0)

    test    %rcx, %rcx
    jz      .Lscalar_setup        # skip vector loop if n < 4

.Lvector_loop:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x
    vmovupd (%rdx), %ymm2         # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1   # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $32, %rsi             # advance x by 4*8 bytes
    add     $32, %rdx             # advance y by 4*8 bytes
    dec     %rcx
    jnz     .Lvector_loop

    # Horizontal reduction of ymm0 (4 doubles) -> xmm0 (low 64 bits = sum)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 128 bits of ymm0
    vaddpd       %xmm1, %xmm0, %xmm0 # xmm0 = low128 + high128
    vhaddpd      %xmm0, %xmm0, %xmm0 # xmm0[63:0] = sum of all 4 elements

.Lscalar_setup:
    mov     %rdi, %rcx            # rcx = n
    and     $3, %rcx              # rcx = n % 4 (remainder count)
    test    %rcx, %rcx
    jz      .Lreturn              # no remainder

.Lscalar_loop:
    movsd   (%rsi), %xmm1         # load x[i]
    mulsd   (%rdx), %xmm1         # multiply by y[i]
    addsd   %xmm1, %xmm0          # accumulate into result (low 64 bits of xmm0)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size dot, .-dot
