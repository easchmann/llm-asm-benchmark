    .globl trmv
    .text

trmv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = L
    mov %rdx, %r14        # r14 = x
    mov %rcx, %r15        # r15 = y

    xor %ebx, %ebx        # i = 0

.Louter:
    cmp %r12, %rbx
    jge .Ldone

    # row_base = &L[i*n]
    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13, %rax, 8), %r10    # r10 = &L[i*n]

    # length = i + 1
    mov %rbx, %r11
    inc %r11

    # Set up pointers for dot product
    mov %r10, %r8         # r8 = pointer into L row
    mov %r14, %r9         # r9 = pointer into x

    # Accumulator (256-bit, holds 4 partial products)
    vpxor %ymm0, %ymm0, %ymm0

    # Main SIMD loop (process 4 doubles at a time)
    cmp $4, %r11
    jl .Ltail

.Lsimd:
    vmovupd (%r8), %ymm2
    vmulpd (%r9), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %r8
    add $32, %r9
    sub $4, %r11
    cmp $4, %r11
    jge .Lsimd

.Ltail:
    # Handle remaining 0-3 elements, accumulate into ymm0[0]
    test %r11, %r11
    jz .Lstore

.Ltail_loop:
    vextractf128 $0, %ymm0, %xmm3
    movsd (%r8), %xmm1
    mulsd (%r9), %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    add $8, %r8
    add $8, %r9
    dec %r11
    jnz .Ltail_loop

.Lstore:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128 $0, %ymm0, %xmm2     # xmm2 = [a, b]
    vextractf128 $1, %ymm0, %xmm3     # xmm3 = [c, d]
    vaddpd %xmm3, %xmm2, %xmm2        # xmm2 = [a+c, b+d]
    unpckhpd %xmm2, %xmm2             # xmm2 = [b+d, b+d]
    addsd %xmm2, %xmm2                # xmm2[0] = a+b+c+d

    movsd %xmm2, (%r15, %rbx, 8)

    inc %rbx
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
