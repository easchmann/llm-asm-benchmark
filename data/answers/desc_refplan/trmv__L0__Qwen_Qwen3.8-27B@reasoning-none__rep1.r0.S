    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Arguments: rdi=n, rsi=L, rdx=x, rcx=y
    # All caller-saved, we can use r8-r15 as needed.

    mov     r8, rdi          # r8 = n
    test    r8, r8
    jle     .Lend

    mov     r9, rsi          # r9 = base of L
    # rdx = base of x, rcx = base of y

    xor     r10, r10         # r10 = i = 0

.Lrow:
    # Compute row pointer: r9 + i*n*8
    mov     r11, r8
    sal     r11, 3           # r11 = n*8
    imul    r11, r10         # r11 = i*n*8
    lea     rsi, [r9 + r11]  # rsi = &L[i][0]

    # Number of valid columns: i+1
    mov     r12, r10
    inc     r12              # r12 = i+1

    # Split into vector (multiples of 4) and tail
    mov     r13, r12
    and     r13, 3           # r13 = tail = (i+1) % 4
    sub     r12, r13         # r12 = (i+1) & ~3, i.e., largest multiple of 4 <= i+1

    # Vector loop: process r12/4 groups of 4
    vpxor   ymm0, ymm0, ymm0
    xor     r14, r14         # r14 = byte offset = 0

.Lvec:
    test    r12, r12
    jle     .Lvec_done

    vmovups ymm1, [rsi + r14]
    vmovups ymm2, [rdx + r14]
    vmulps  ymm2, ymm1, ymm2
    vaddps  ymm0, ymm0, ymm2

    add     r14, 32
    sub     r12, 4
    jmp     .Lvec

.Lvec_done:
    # Reduce ymm0 = [p0, p1, p2, p3] to scalar
    # xmm0 = [p0, p1] (low half of ymm0)
    vextractf128 xmm1, ymm0, 1      # xmm1 = [p2, p3]
    vaddpd   xmm1, xmm0, xmm1       # xmm1 = [p0+p2, p1+p3]
    vshufpd  xmm2, xmm1, xmm1, 1   # xmm2 = [p1+p3, p0+p2]
    vaddpd   xmm1, xmm1, xmm2       # xmm1 = [sum, sum]
    vextractf128 xmm0, xmm1, 0      # xmm0 = [sum, sum] (just to be safe)

    # Tail: process r13 more elements, starting at index (r14>>3)
    shr     r14, 3           # r14 = starting column index
    mov     r15, r10         # r15 = i (last valid column)

.Ltail:
    test    r13, r13
    jle     .Ltail_done

    vmovsd  xmm1, [rdx + r14*8]
    vmulsd  xmm1, xmm1, [rsi + r14*8]
    vaddsd  xmm0, xmm0, xmm1

    inc     r14
    dec     r13
    jmp     .Ltail

.Ltail_done:
    vmovsd  [rcx + r10*8], xmm0

    inc     r10
    cmp     r10, r8
    jl      .Lrow

.Lend:
    vzeroupper
    ret

    .size trmv, .-trmv
