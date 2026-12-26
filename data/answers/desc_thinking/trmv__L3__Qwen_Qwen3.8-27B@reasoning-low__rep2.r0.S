    .text
    .globl trmv
    .type trmv, @function
    .size trmv, .-trmv

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     r8, rdi              # n
    xor     r9, r9               # i = 0
    mov     r10, rdx             # x base
    mov     r11, rcx             # y pointer (advances each row)
    mov     r13, rsi             # pointer to current row in L

.L_outer:
    # r13 points to &L[i*n] (start of row i)
    # length of dot product = i + 1
    lea     r14, [r9 + 1]        # i + 1

    mov     r15, r13             # ptr into L row
    mov     r16, r10             # ptr into x (always from start)

    vxorpd  ymm0, ymm0, ymm0    # accumulator = 0

    # Process full groups of 4
    mov     r17, r14
    shr     r17, 2               # number of 4-element groups

.L_vec:
    test    r17, r17
    jz      .L_tail_start
    vmovupd ymm2, [r15]
    vmovupd ymm3, [r16]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    add     r15, 32
    add     r16, 32
    dec     r17
    jmp     .L_vec

.L_tail_start:
    # Handle remaining 0-3 elements
    mov     r17, r14
    and     r17, 3

.L_tail:
    test    r17, r17
    jz      .L_store
    vmovsd  xmm2, [r15]
    vmovsd  xmm3, [r16]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  xmm0, xmm0, xmm2
    add     r15, 8
    add     r16, 8
    dec     r17
    jmp     .L_tail

.L_store:
    # Horizontal sum of ymm0: [d0,d1,d2,d3] -> d0+d1+d2+d3
    vextractf128 xmm1, ymm0, 1
    vaddpd   xmm0, xmm0, xmm1   # [d0+d2, d1+d3]
    movhpd   xmm1, xmm0         # xmm1 = d1+d3
    vaddsd   xmm0, xmm0, xmm1   # d0+d1+d2+d3

    vmovsd   [r11], xmm0        # y[i] = result

    # Advance to next row
    inc     r9
    add     r11, 8              # y += 8
    lea     r13, [r13 + r8*8]   # L row pointer += n*8
    cmp     r9, r8
    jl      .L_outer

    vzeroupper
    ret
