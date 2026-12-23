    .globl syrk
    .type syrk, @function

syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Save arguments to callee-saved registers
    mov     %rdi, %r12      // r12 = n
    mov     %rsi, %r13      // r13 = m
    mov     %r8,  %r14      // r14 = C
    mov     %r9,  %r15      // r15 = A
    // xmm0 = alpha, xmm1 = beta

    xor     %rbx, %rbx      // i = 0

.Louter:
    // r10 = &A[i][0] = A + i*m*8
    mov     %r13, %rax
    imul    %rbx, %rax
    sal     %rax, 3
    lea     (%r15, %rax), %r10

    // rcx = &C[i][0] = C + i*n*8
    mov     %r12, %rax
    imul    %rbx, %rax
    sal     %rax, 3
    lea     (%r14, %rax), %rcx

    xor     %rbp, %rbp      // j = 0

.Linner:
    // r11 = &A[j][0] = A + j*m*8
    mov     %r13, %rax
    imul    %rbp, %rax
    sal     %rax, 3
    lea     (%r15, %rax), %r11

    // Compute dot product of A[i] (at r10) and A[j] (at r11), length = m
    vxorpd  %ymm2, %ymm2, %ymm2

    mov     %r10, %r8
    mov     %r11, %r9
    mov     %r13, %rax
    shr     %rax, 3              // m / 8 iterations

    jz      .Ldot_rem

.Ldot8:
    vmovupd (%r8), %ymm3
    vmulpd  (%r9), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $64, %r8
    add     $64, %r9
    dec     %rax
    jnz     .Ldot8

.Ldot_rem:
    // Handle m % 8 remaining elements (0 to 7) with scalar adds
    mov     %r13, %rax
    and     $7, %rax
    jz      .Ldot_done

.Ldot1:
    vmovsd  (%r9), %xmm3
    vmulsd  (%r8), %xmm3, %xmm3
    vaddsd  %xmm3, %ymm2, %ymm2
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Ldot1

.Ldot_done:
    // Reduce ymm2 (8 partial sums) to a single scalar
    vextractf128 $1, %ymm2, %xmm4
    vaddpd     %xmm2, %xmm4, %xmm4
    movhlps    %xmm4, %xmm5
    vaddpd     %xmm4, %xmm5, %xmm4
    movhlps    %xmm4, %xmm5
    vaddsd     %xmm5, %xmm4, %xmm4
    // xmm4[0] now holds the full dot product

    // C[i][j] = alpha * dot + beta * C[i][j]
    vmulsd  %xmm0, %xmm4, %xmm4
    vmulsd  (%rcx, %rbp, 8), %xmm1, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%rcx, %rbp, 8)

    // Advance j
    inc     %rbp
    cmp     %rbx, %rbp
    jle     .Linner

    // Advance i
    inc     %rbx
    cmp     %r12, %rbx
    jne     .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size syrk, .-syrk
