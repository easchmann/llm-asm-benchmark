.arch x86-64
.text
.globl trmv
.type trmv, @function
.size trmv, .-trmv

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     r8, rdi              # n
    xor     r9, r9               # i = 0
    mov     r10, rdx             # x base
    mov     r11, rcx             # y pointer
    mov     r13, rsi             # L row pointer

.L_outer:
    lea     r14, [r9 + 1]        # i + 1 = length of dot product

    mov     r15, r13             # ptr into L row
    mov     r16, r10             # ptr into x

    xorpd   xmm0, xmm0          # accumulator = 0

    # Process full groups of 2 doubles
    mov     r17, r14
    shr     r17, $1              # number of 2-element groups

.L_vec:
    test    r17, r17
    jz      .L_tail_start
    movupd  xmm2, [r15]
    movupd  xmm3, [r16]
    mulpd   xmm2, xmm2, xmm3
    addpd   xmm0, xmm0, xmm2
    add     r15, $16
    add     r16, $16
    dec     r17
    jmp     .L_vec

.L_tail_start:
    mov     r17, r14
    and     r17, $1

.L_tail:
    test    r17, r17
    jz      .L_store
    movsd   xmm2, [r15]
    movsd   xmm3, [r16]
    mulsd   xmm2, xmm2, xmm3
    addsd   xmm0, xmm0, xmm2
    add     r15, $8
    add     r16, $8
    dec     r17
    jmp     .L_tail

.L_store:
    # Horizontal sum: [d0, d1] -> d0 + d1
    movhpd  xmm1, xmm0           # xmm1 = high element (d1)
    addsd   xmm0, xmm0, xmm1     # d0 + d1

    movsd   [r11], xmm0          # y[i] = result

    # Advance to next row
    inc     r9
    add     r11, $8              # y += 8
    lea     r13, [r13 + r8*8]   # L row pointer += n*8
    cmp     r9, r8
    jl      .L_outer

    ret
