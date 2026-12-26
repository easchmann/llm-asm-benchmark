    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Input: rdi = n, rsi = x
    # Output: xmm0 = sqrt(sum(x[i]^2))

    xor     %eax, %eax              # clear rax (will use as chunk counter)
    mov     %rdi, %rax              # copy n to rax
    shr     $2, %rax                # rax = n / 4 (number of full chunks)

    # Initialize vector accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = {0,0,0,0}

    test    %rax, %rax
    jz      .Ltail                  # if n < 4, skip main loop

.Lmain_loop:
    vmovupd (%rsi), %ymm1           # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm2     # square each
    vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
    addq    $32, %rsi               # advance pointer by 4*8 bytes
    dec     %rax
    jnz     .Lmain_loop

    # Horizontal reduction of ymm0 → scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low2 + high2
    vpermilpd $1, %xmm0, %xmm1       # xmm1 = swapped lanes
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = sum of both lanes

.Ltail:
    # Handle remaining elements (n % 4)
    mov     %rdi, %rcx
    and     $3, %ecx                # rcx = n & 3
    test    %rcx, %rcx
    jz      .Lsqrt

.Ltail_loop:
    movsd   (%rsi), %xmm1           # load one double
    mulsd   %xmm1, %xmm1            # square it
    addsd   %xmm1, %xmm0            # add to accumulator
    addq    $8, %rsi                 # advance pointer
    dec     %rcx
    jnz     .Ltail_loop

.Lsqrt:
    sqrtsd  %xmm0, %xmm0            # sqrt(sum of squares)
    vzeroupper                       # clear upper YMM state (good practice)
    ret

    .size nrm2, .-nrm2
