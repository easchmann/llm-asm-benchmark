    .text
    .globl trmv
    .type trmv, @function

trmv:
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r12, rdi        # r12 = n
    mov    r13, rsi        # r13 = L
    mov    r14, rdx        # r14 = x
    mov    r15, rcx        # r15 = y

    mov    r8, r12
    shl    r8, 3           # r8 = n * 8 (row stride in bytes)

    mov    r9, r13         # r9 = current L row pointer
    xor    eax, eax        # i = 0

.Louter:
    cmp    rax, r12
    jae    .Ldone

    lea    rcx, [rax + 1]  # rcx = i + 1 = dot-product length

    # r9   = &L[i*n]  (row pointer)
    # r14  = &x[0]

    mov    r10, rcx
    shr    r10, 2          # r10 = number of 4-element AVX groups

    vxorpd ymm0, ymm0, ymm0   # vector accumulator
    vxorpd xmm1, xmm1, xmm1   # scalar tail accumulator

    mov    r11, r9         # r11 = L element pointer
    mov    rdx, r14        # rdx = x element pointer

.Lavx:
    test   r10, r10
    je     .Ltail
    vmovupd ymm2, [r11]
    vmovupd ymm3, [rdx]
    vmulpd  ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    add     r11, 32
    add     rdx, 32
    dec     r10
    jmp     .Lavx

.Ltail:
    mov    r10, rcx
    and    r10, $3         # r10 = remaining scalar elements (0..3)

.Ltail_loop:
    test   r10, r10
    je     .Lsum
    vmovsd xmm2, [r11]
    vmovsd xmm3, [rdx]
    vmulsd xmm2, xmm3
    addsd  xmm1, xmm1, xmm2
    add    r11, 8
    add    rdx, 8
    dec    r10
    jmp    .Ltail_loop

.Lsum:
    # Horizontal sum of ymm0 = [a, b, c, d]
    vextractf128 xmm2, ymm0, 1    # xmm2 = [c, d]
    vaddpd       xmm0, xmm0, xmm2 # xmm0 = [a+c, b+d]
    movhlps      xmm2, xmm0       # xmm2 = [b+d, b+d]
    vaddsd       xmm0, xmm0, xmm2 # xmm0 = [a+b+c+d, b+d]
    vaddsd       xmm0, xmm0, xmm1 # add scalar tail

    # Store result to y[i]
    mov    r10, rax
    shl    r10, 3
    movsd  [r15 + r10], xmm0

    # Advance to next row
    add    r9, r8
    inc    rax
    jmp    .Louter

.Ldone:
    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    ret

    .size trmv, .-trmv
