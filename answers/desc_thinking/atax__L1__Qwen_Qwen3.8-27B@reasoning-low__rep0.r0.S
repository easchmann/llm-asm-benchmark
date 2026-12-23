    .text
    .globl atax

atax:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Save parameters to callee-saved registers
    mov     r10, rdi        # r10 = m
    mov     r11, rsi        # r11 = n
    mov     r12, rdx        # r12 = A
    mov     r13, rcx        # r13 = x
    mov     r14, r8         # r14 = y
    mov     r15, r9         # r15 = tmp

    # Compute row stride in bytes
    mov     rbx, r11
    sal     rbx, 3          # rbx = n * 8

    # ============================================================
    # Step 1: Zero y (n doubles)
    # ============================================================
    mov     rax, r14        # rax = write pointer
    mov     rcx, r11
    shr     rcx, 3          # rcx = n/8
    jz      .s1t
    lea     rdx, [rcx*64]
    lea     rdx, [rax+rdx]  # rdx = end pointer
    vxorps  ymm0, ymm0, ymm0
.s1l:
    vmovups [rax], ymm0
    vmovups [rax+32], ymm0
    add     rax, 64
    cmp     rax, rdx
    jne     .s1l
.s1t:
    mov     rcx, r11
    and     rcx, 7          # rcx = n%8
    jz      .s2
    vxorps  xmm0, xmm0, xmm0
.s1tl:
    movsd   [rax], xmm0
    add     rax, 8
    dec     rcx
    jnz     .s1tl

    # ============================================================
    # Step 2: tmp[i] = dot(A[i], x) for i = 0..m-1
    # ============================================================
.s2:
    mov     rdi, r10        # rdi = i
    jz      .s3

.s2o:
    # Compute row pointer: &A[i*n]
    mov     rax, rdi
    imul    rax, rbx
    lea     rsi, [r12+rax]  # rsi = &A[i*n]

    # Initialize accumulator
    vxorps  ymm0, ymm0, ymm0

    # Main inner loop: process 8 doubles at a time
    mov     rcx, r11
    shr     rcx, 3          # rcx = n/8
    jz      .s2t
    mov     rdx, r13        # rdx = &x[0]

.s2i:
    vmovupd ymm1, [rsi]
    vmovupd ymm2, [rdx]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rsi, 64
    add     rdx, 64
    dec     rcx
    jnz     .s2i

    # Tail: handle remaining n%8 elements
.s2t:
    mov     rcx, r11
    and     rcx, 7
    jz      .s2r
.s2tl:
    movsd   xmm1, [rsi]
    movsd   xmm2, [rdx]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .s2tl

    # Reduce ymm0 (8 lanes) to scalar
.s2r:
    vextractf128 xmm1, ymm0, 0     # xmm1 = [a, b, c, d]
    vextractf128 xmm2, ymm0, 1     # xmm2 = [e, f, g, h]
    vaddpd    xmm1, xmm1, xmm2     # [a+e, b+f, c+g, d+h]
    vmovhlps  xmm2, xmm1           # [c+g, d+h, ...]
    vaddpd    xmm1, xmm1, xmm2     # [a+e+c+g, b+f+d+h, ...]
    vaddsd    xmm1, xmm1, xmm2     # [total, ...]

    # Store result to tmp[i]
    mov     rax, rdi
    sal     rax, 3
    movsd   [r15+rax], xmm1

    inc     rdi
    cmp     rdi, r10
    jl      .s2o

    # ============================================================
    # Step 3: y[j] += A[i][j] * tmp[i] for all i, j
    # ============================================================
.s3:
    mov     rdi, r10        # rdi = i
    jz      .done

.s3o:
    # rax = i*8 (offset into tmp)
    mov     rax, rdi
    sal     rax, 3

    # Broadcast tmp[i] to all 8 YMM lanes
    vbroadcastsd ymm0, [r15+rax]
    vextractf128 xmm3, ymm0, 0   # xmm3 = tmp[i] (for tail)

    # Row pointer: &A[i*n]
    mov     rcx, rdi
    imul    rcx, rbx
    lea     rsi, [r12+rcx]

    # y pointer
    mov     rdx, r14        # rdx = &y[0]

    # Main inner loop: 8 doubles at a time
    mov     r8, r11
    shr     r8, 3           # r8 = n/8
    jz      .s3t

.s3i:
    vmovupd ymm1, [rsi]     # A[i][j..j+7]
    vmovupd ymm2, [rdx]     # y[j..j+7]
    vmulpd  ymm1, ymm1, ymm0
    vaddpd  ymm2, ymm2, ymm1
    vmovupd [rdx], ymm2
    add     rsi, 64
    add     rdx, 64
    dec     r8
    jnz     .s3i

    # Tail: handle remaining n%8 elements
.s3t:
    mov     r8, r11
    and     r8, 7
    jz      .s3n
.s3tl:
    movsd   xmm1, [rsi]
    mulsd   xmm1, xmm3
    movsd   xmm2, [rdx]
    addsd   xmm2, xmm1
    movsd   [rdx], xmm2
    add     rsi, 8
    add     rdx, 8
    dec     r8
    jnz     .s3tl

.s3n:
    inc     rdi
    cmp     rdi, r10
    jl      .s3o

    # ============================================================
    # Epilogue
    # ============================================================
.done:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
