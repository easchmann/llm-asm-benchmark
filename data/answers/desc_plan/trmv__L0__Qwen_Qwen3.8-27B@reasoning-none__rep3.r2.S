    .file   "trmv.S"
    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y

    # Save callee-saved registers we will use
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r8
    push    %r9
    push    %r10
    push    %r11
    push    %rax

    # Set up pointers
    mov     %rdi, %r15        # r15 = n
    mov     %rsi, %r12        # r12 = L
    mov     %rdx, %r13        # r13 = x
    mov     %rcx, %r14        # r14 = y

    xor     %r8, %r8          # r8 = i (outer loop counter)

outer_loop:
    cmp     %r15, %r8         # if i == n, exit
    jge     .Ldone

    # For row i, we need to compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    # len = i + 1
    mov     %r8, %r9
    inc     %r9               # r9 = i + 1 = length of inner loop

    # Compute pointer to L[i*n]
    # offset = i * n * 8 bytes
    mov     %r8, %rax
    imul    %r15, %rax        # rax = i * n
    shl     $3, %rax          # rax = i * n * 8
    lea     (%r12, %rax), %rbx   # rbx = L + i*n (pointer to start of row i)

    # Pointer to x[0]
    mov     %r13, %rsi          # rsi = x pointer (for inner loop)

    # len = i + 1
    mov     %r9, %rcx           # rcx = len

    # Zero accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop: while rcx >= 4
.Lvec_body:
    cmp     $4, %rcx
    jl      .Lscalar_tail

    # Load 4 doubles from L row (rbx)
    vmovupd (%rbx), %ymm1
    # Load 4 doubles from x (rsi)
    vmovupd (%rsi), %ymm2
    # Multiply: ymm3 = ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    # Accumulate: ymm0 += ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    # Advance pointers
    add     $32, %rbx
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .Lvec_body

.Lscalar_tail:
    # rcx remaining elements (0, 1, 2, or 3)
    # Use scalar multiply-add
.Lscalar_loop:
    test    %rcx, %rcx
    jz      .Lstore_y

    movsd   (%rbx), %xmm1
    movsd   (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $8, %rbx
    add     $8, %rsi
    dec     %rcx
    jmp     .Lscalar_loop

.Lstore_y:
    # Store result to y[i]
    # y + i * 8
    mov     %r8, %rax
    shl     $3, %rax
    movsd   %xmm0, (%r14, %rax)

    # Increment i
    inc     %r8
    jmp     outer_loop

.Ldone:
    # Restore registers
    vzeroupper
    pop     %rax
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
