.section .text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd  %ymm0, %ymm0, %ymm0        # zero accumulator (4 doubles)

    mov     %rdi, %rcx                 # copy n
    shr     $2, %rcx                   # rcx = n / 4 (number of 4-element chunks)
    test    %rcx, %rcx
    jz      .Lremainder                # if n < 4, skip vector loop

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1              # load 4 doubles from x
    vmovupd (%rdx), %ymm2              # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1        # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate
    add     $32, %rsi                  # advance x by 4*8 = 32 bytes
    add     $32, %rdx                  # advance y
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder:
    and     $3, %rdi                   # rdi = n % 4
    test    %rdi, %rdi
    jz      .Lhsum                     # no remainder

    vxorpd  %xmm1, %xmm1, %xmm1        # scalar accumulator for remainder
.Lscalar_loop:
    vmovsd  (%rsi), %xmm2              # load one double from x
    vmulsd  (%rdx), %xmm2, %xmm2       # multiply by y
    vaddsd  %xmm2, %xmm1, %xmm1        # accumulate in xmm1
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal sum of the 4 partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm2      # high 128 bits -> xmm2
    vaddpd  %xmm2, %xmm0, %xmm0        # xmm0 = low128 + high128 (two doubles)
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0 = [total, total]
    # Add scalar remainder (in xmm1) to the low element
    vaddsd  %xmm1, %xmm0, %xmm0
    ret

.size dot, .-dot
