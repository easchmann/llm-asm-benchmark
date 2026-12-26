    .globl bicg
    .type  bicg, @function

bicg:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    # 7th argument (r) is at [rsp+56] after 6 pushes
    mov     r15, [rsp+56]

    mov     r12, rdi         # m
    mov     r13, rsi         # n
    mov     r14, rdx         # A
    # rcx = s, r8 = q, r9 = p, r15 = r

    # --- Zero s[0..m-1] ---
    vpxor   ymm0, ymm0, ymm0
    mov     rbp, rcx
    mov     rbx, r12
    shr     rbx, 2
.Lzero_main:
    test    rbx, rbx
    jz      .Lzero_tail
    vmovupd [rbp], ymm0
    add     rbp, 32
    dec     rbx
    jmp     .Lzero_main
.Lzero_tail:
    mov     rbx, r12
    and     rbx, 3
.Lzero_scalar:
    test    rbx, rbx
    jz      .Lzero_done
    vmovsd  [rbp], xmm0
    add     rbp, 8
    dec     rbx
    jmp     .Lzero_scalar
.Lzero_done:

    # --- Main row loop: for i = 0..n-1 ---
    xor     ebx, ebx
.Lrow_loop:
    cmp     ebx, r13
    jge     .Lfinish

    # rbp = &A[i*m]
    mov     rax, r12
    shl     rax, 3
    imul    rax, rbx
    lea     rbp, [r14 + rax]

    # ymm0 = broadcast r[i]
    vpbroadcastsd ymm0, [r15 + rbx*8]

    # ymm1 = 0 (accumulator for q[i] dot product)
    vpxor   ymm1, ymm1, ymm1

    # Column main loop: j = 0, 4, 8, ... < (m & ~3)
    xor     r11d, r11d
    mov     r10, r12
    and     r10, -4

.Lcol_main:
    cmp     r11, r10
    jge     .Lcol_tail

    # Load A row chunk and p chunk
    vmovupd ymm2, [rbp + r11*8]
    vmovupd ymm3, [r9 + r11*8]

    # q_acc += A_chunk * p_chunk
    vmulpd  ymm3, ymm3, ymm2
    vaddpd  ymm1, ymm1, ymm3

    # s[j..j+3] += A_chunk * r[i]
    vmovupd ymm4, [rcx + r11*8]
    vmulpd  ymm2, ymm2, ymm0
    vaddpd  ymm4, ymm4, ymm2
    vmovupd [rcx + r11*8], ymm4

    add     r11, 4
    jmp     .Lcol_main

.Lcol_tail:
    # Handle m%4 remaining scalar elements
    mov     r10, r12
    sub     r10, r11
    test    r10, r10
    jz      .Lcol_done

.Lcol_scalar:
    vmovsd  xmm2, [rbp + r11*8]
    vmovsd  xmm3, [r9 + r11*8]
    vmulpd  xmm3, xmm3, xmm2
    vaddpd  xmm1, xmm1, xmm3

    vmovsd  xmm4, [rcx + r11*8]
    vmulpd  xmm2, xmm2, xmm0
    vaddpd  xmm4, xmm4, xmm2
    vmovsd  [rcx + r11*8], xmm4

    inc     r11
    dec     r10
    test    r10, r10
    jnz     .Lcol_scalar
.Lcol_done:

    # Horizontal sum of ymm1 -> q[i]
    vextractf128 xmm4, ymm1, 1
    vaddpd   xmm1, xmm1, xmm4
    vshufpd  xmm4, xmm1, xmm1, 1
    vaddpd   xmm1, xmm1, xmm4
    vmovsd   [r8 + rbx*8], xmm1

    inc     ebx
    jmp     .Lrow_loop

.Lfinish:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

    .size bicg, .-bicg
