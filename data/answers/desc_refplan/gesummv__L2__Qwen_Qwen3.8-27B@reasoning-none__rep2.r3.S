    .globl gesummv
    .text

gesummv:
    # Save alpha and beta
    push    rbp
    mov     rbp, rsp
    sub     rsp, 32
    movsd   [rbp-16], xmm0          # alpha
    movsd   [rbp-24], xmm1          # beta

    mov     rbx, rdi                # rbx = n
    mov     r12, rsi                # r12 = A
    mov     r13, rdx                # r13 = B
    mov     r14, rcx                # r14 = tmp
    mov     r15, r8                 # r15 = x
    mov     r10, r9                 # r10 = y

    xor     r9, r9                  # r9 = i (row index)
    mov     rax, rbx
    and     rax, -4                 # rax = n & -4

.Lrow_loop:
    cmp     r9, rbx
    jge     .Ldone

    # Compute row offset = i * n * 8
    mov     rdx, r9
    imul    rdx, rbx
    shl     rdx, 3

    lea     rcx, [r12 + rdx]        # rcx = &A[i][0]
    lea     r8,  [r13 + rdx]        # r8  = &B[i][0]
    mov     rsi, r15                # rsi = x

    vpxor   ymm2, ymm2, ymm2        # acc_A
    vpxor   ymm3, ymm3, ymm3        # acc_B

    # Vector part
    mov     r11, rax
    test    r11, r11
    jz      .Lscalar_start

.Lvec_inner:
    vmovupd ymm4, [rsi]
    vmovupd ymm5, [rcx]
    vmovupd ymm6, [r8]

    vmulpd  ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5

    vmulpd  ymm6, ymm4
    vaddpd  ymm3, ymm3, ymm6

    add     rsi, 32
    add     rcx, 32
    add     r8, 32
    dec     r11
    jnz     .Lvec_inner

.Lscalar_start:
    mov     r11, rbx
    and     r11, 3
    test    r11, r11
    jz      .Lreduce

.Lscalar_inner:
    vmovsd  xmm4, [rsi]
    vmovsd  xmm5, [rcx]
    vmovsd  xmm6, [r8]

    vmulsd  xmm5, xmm4
    vmulsd  xmm6, xmm4

    vextractf128 xmm7, ymm2, 0
    addsd   xmm7, xmm5
    vinsertf128 ymm2, ymm2, xmm7, 0

    vextractf128 xmm7, ymm3, 0
    addsd   xmm7, xmm6
    vinsertf128 ymm3, ymm3, xmm7, 0

    add     rsi, 8
    add     rcx, 8
    add     r8, 8
    dec     r11
    jnz     .Lscalar_inner

.Lreduce:
    # Sum ymm2
    vextractf128 xmm4, ymm2, 0
    vextractf128 xmm5, ymm2, 1
    addpd   xmm4, xmm5
    vextractf128 xmm5, xmm4, 1
    addsd   xmm4, xmm5              # xmm4 = sum_A

    # Sum ymm3
    vextractf128 xmm5, ymm3, 0
    vextractf128 xmm6, ymm3, 1
    addpd   xmm5, xmm6
    vextractf128 xmm6, xmm5, 1
    addsd   xmm5, xmm6              # xmm5 = sum_B

    # Load alpha and beta
    movsd   xmm6, [rbp-16]          # alpha
    movsd   xmm7, [rbp-24]          # beta

    vmulsd  xmm6, xmm4              # alpha * sum_A
    vmulsd  xmm7, xmm5              # beta * sum_B
    addsd   xmm6, xmm7              # xmm6 = y[i]

    # Store y[i] and tmp[i]
    mov     rdx, r9
    shl     rdx, 3
    movsd   [r10 + rdx], xmm6       # y[i]
    movsd   [r14 + rdx], xmm4       # tmp[i] = sum_A

    inc     r9
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    mov     rsp, rbp
    pop     rbp
    ret
