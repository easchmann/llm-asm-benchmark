    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    # return double in xmm0

    vzeroupper
    vpxor   %ymm0, %ymm0, %ymm0      # ymm0 = 0.0

    # Prepare vector loop bound
    mov     %rdi, %rax
    and     $-4, %rax                # rax = n & ~3 (multiple of 4)

    xor     %rcx, %rcx               # i = 0

    # Vector loop: process 4 doubles at a time
2:
    cmp     %rax, %rcx
    jge     3f                       # if i >= vector_end, exit

    vmovupd (%rsi,%rcx,8), %ymm1     # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate

    add     $4, %rcx
    jmp     2b

3:
    # Reduction: combine 4 lanes to scalar
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = lower + upper

    vunpckhpd %xmm0, %xmm0, %xmm1    # xmm1 = high lane of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 low = sum of both lanes

    # Scalar tail loop for remaining (n % 4) elements
4:
    cmp     %rdi, %rcx
    jge     5f                       # if i >= n, done

    movsd   (%rsi,%rcx,8), %xmm1     # load x[i]
    mulsd   (%rdx,%rcx,8), %xmm1     # multiply by y[i]
    addsd   %xmm1, %xmm0             # accumulate

    inc     %rcx
    jmp     4b

5:
    vzeroupper
    ret
