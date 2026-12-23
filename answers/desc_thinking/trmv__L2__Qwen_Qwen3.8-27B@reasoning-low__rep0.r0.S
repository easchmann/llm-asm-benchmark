    .globl trmv
    .text

trmv:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = L base
    mov %rdx, %r14        # r14 = x base
    mov %rcx, %r15        # r15 = y base

    xor %ebx, %ebx        # rbx = i (row index) = 0

.Louter:
    cmp %r12, %rbx
    jge .Ldone

    # Compute pointer to row i of L: &L[i*n]
    mov %rbx, %rax
    imul %r12, %rax       # rax = i * n
    shl $3, %rax          # rax = i * n * 8 (byte offset)
    lea (%r13, %rax), %r8 # r8 = &L[i*n]

    # Dot product length = i + 1
    mov %rbx, %r9
    inc %r9

    # Initialize accumulators
    vpxor %ymm0, %ymm0    # ymm0 = SIMD accumulator (4 doubles)
    xorps %xmm1, %xmm1   # xmm1 = scalar tail accumulator

    # If length < 4, skip directly to scalar tail
    cmp $4, %r9
    jl .Ltail

.Lsimd:
    cmp $4, %r9
    jl .Ltail
    vmulpd (%r8), (%r14), %ymm2    # ymm2 = L_chunk * x_chunk
    vaddpd %ymm2, %ymm0, %ymm0     # ymm0 += ymm2
    add $32, %r8
    add $32, %r14
    sub $4, %r9
    jmp .Lsimd

.Ltail:
    # Process remaining 0-3 elements scalarly
    test %r9, %r9
    jz .Ltail_end
    movsd (%r8), %xmm3
    mulsd (%r14), %xmm3
    addsd %xmm3, %xmm1
    add $8, %r8
    add $8, %r14
    dec %r9
    jmp .Ltail

.Ltail_end:
    # Horizontal sum of ymm0 (4 doubles) into xmm0
    vmovhpd %ymm0, %ymm2             # ymm2 = [d2, d3, 0, 0]
    vaddpd %ymm2, %ymm0, %ymm0       # ymm0 = [d0+d2, d1+d3, 0, 0]
    vextractf128 $0, %ymm0, %xmm0    # xmm0 = [d0+d2, d1+d3]
    vmovhpd %xmm0, %xmm3             # xmm3[63:0] = d1+d3
    vaddsd %xmm3, %xmm0, %xmm0       # xmm0[63:0] = d0+d1+d2+d3
    vaddsd %xmm0, %xmm1, %xmm1       # xmm1 = total

    # Store y[i]
    movsd %xmm1, (%r15, %rbx, 8)

    inc %rbx
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
