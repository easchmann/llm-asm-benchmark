.globl dot
.text

dot:
    # Check if n is large enough for vectorization (at least 4 elements for AVX2)
    cmp     $4, %rdi
    jl      .Lscalar_only

    # Process in blocks of 4 doubles (32 bytes using AVX2)
    xor     %eax, %eax                     # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0            # sum = 0.0 (YMM0 accumulation)

.Lvector_loop:
    # Load 4 doubles from x[i..i+3]
    vmovupd (%rsi, %rax, 8), %ymm2         # load x[i..i+3]
    vmovupd (%rdx, %rax, 8), %ymm3         # load y[i..i+3]

    vmulpd  %ymm3, %ymm2, %ymm2            # multiply element-wise
    vaddpd  %ymm2, %ymm0, %ymm0            # accumulate

    add     $4, %rax
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .Lvector_loop

    # Horizontal sum of YMM0 (4 doubles) into XMM0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1  # get high 128 bits
    vaddpd  %ymm1, %ymm0, %ymm0            # add high and low parts
    vpermilpd $0x01, %ymm0, %ymm1          # swap doubles within 128-bit half
    vaddpd  %ymm1, %ymm0, %ymm0            # add
    vmovddup %xmm0, %xmm1                  # copy lower double to upper
    vaddsd  %xmm1, %xmm0, %xmm0            # final scalar in XMM0

    # If no remainder, return
    test    %rdi, %rdi
    jz      .Ldone

    # Remainder loop: add up to 3 remaining elements to existing sum
.Lremainder_loop:
    movsd   (%rsi, %rax, 8), %xmm1         # load x[i]
    movsd   (%rdx, %rax, 8), %xmm2         # load y[i]
    mulsd   %xmm2, %xmm1                   # multiply
    addsd   %xmm1, %xmm0                   # accumulate
    inc     %rax
    dec     %rdi
    jnz     .Lremainder_loop

    ret

.Lscalar_only:
    # n < 4: scalar loop from start
    xor     %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0            # sum = 0.0
.Lscalar_loop:
    movsd   (%rsi, %rax, 8), %xmm1
    movsd   (%rdx, %rax, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    dec     %rdi
    jnz     .Lscalar_loop
    ret

.Ldone:
    ret
