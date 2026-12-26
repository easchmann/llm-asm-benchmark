    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi          # n
    mov     r13, rsi          # a
    mov     r14, rdx          # out
    xor     r15, r15          # running sum = 0
    xor     rax, rax          # index = 0

    # Number of full 8-element blocks
    mov     rcx, r12
    shr     rcx, 3

    test    rcx, rcx
    jz      .remainder

.align 4
.loop:
    # Load 8 elements (unaligned)
    vmovdqu ymm0, [r13 + rax*8]

    # Horizontal sum of 8 elements (ymm0 preserved)
    vpermq    $0x32107654, ymm0, ymm1   # [a4,a5,a6,a7,a0,a1,a2,a3]
    vpaddq    ymm1, ymm0                 # [s0,s1,s2,s3,s0,s1,s2,s3]
    vpermq    $0x1032, ymm1, ymm2        # [s2,s3,s0,s1,...]
    vpaddq    ymm1, ymm2                 # [s0+s2, s1+s3, ...]
    vextracti128 $0, ymm1, xmm1          # xmm1 = [s0+s2, s1+s3]
    pslldq    $8, xmm1, xmm2             # xmm2 = [s1+s3, 0]
    vpaddq    xmm1, xmm2                 # xmm1[63:0] = total sum
    movq    r11, xmm1                    # r11 = sum of 8 elements

    # Add running sum to each element
    vmovq        xmm3, r15
    vpbroadcastq ymm3, xmm3
    vpaddq       ymm0, ymm3

    # Store
    vmovdqu [r14 + rax*8], ymm0

    # Update running sum
    add     r15, r11

    # Advance
    add     rax, 8
    dec     rcx
    jnz     .loop

.remainder:
    # Handle remaining 0-7 elements with scalar loop
    mov     rcx, r12
    and     rcx, 7
    test    rcx, rcx
    jz      .done

.rem_loop:
    mov     r11, [r13 + rax*8]
    add     r15, r11
    mov     [r14 + rax*8], r15
    inc     rax
    dec     rcx
    jnz     .rem_loop

.done:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    ret

    .size prefix_sum, .-prefix_sum
