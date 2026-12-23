    .globl scal
    .text

scal:
    # rdi = n
    # rsi = x
    # xmm0 = a (double)

    # Check if n is large enough for the vector loop
    # Vector loop processes 4 doubles at a time, so we need at least 4 elements
    movl %edi, %ecx          # ecx will be used as the counter for vector loop
    andl $-4, %edi            # edi = n & -4 (end of vector part)

    # If n < 4, skip vector loop
    cmpl $3, %edi
    jle 1f                    # if n < 4, jump to scalar tail

    # Broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles at a time
    .Lvec_loop:
    vmovapd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%rsi)
    addq    $32, %rsi         # advance by 4 doubles (4 * 8 = 32 bytes)
    addl    $4, %ecx
    cmpl    %edi, %ecx
    jl      .Lvec_loop

1:
    # Scalar tail: process remaining elements
    # ecx = number of elements processed by vector loop
    # edi = n (original)
    cmpl    %edi, %ecx
    jge     2f

    .Lscalar_loop:
    vmulsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    addl    $1, %ecx
    cmpl    %edi, %ecx
    jl      .Lscalar_loop

2:
    vzeroupper
    ret
