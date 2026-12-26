    .globl syrk
    .type syrk, @function

syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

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
    sal     $3, %rax
    lea     (%r15, %rax), %r10

    // rcx = &C[i][0] = C + i*n*8
    mov     %r12, %rax
    imul    %rbx, %rax
    sal     $3, %rax
    lea     (%r14, %rax), %rcx

    xor     %rbp, %rbp      // j = 0

.Linner:
    // r11 = &A[j][0] = A + j*m*8
    mov     %r13, %rax
    imul    %rbp, %rax
    sal     $3, %rax
    lea     (%r15, %rax), %r11

    // Compute dot product of A[i] (at r10) and A[j] (at r11), length = m
    vxorpd  %xmm2, %xmm2, %xmm2

    mov     %r10, %r8
    mov     %r11, %r9
    mov     %r13, %rax
    shr     $1, %rax              // m / 2 iterations (2 doubles per iteration)

    jz      .Ldot_rem

.Ldot2:
    vmovupd (%r8), %xmm3
    vmulpd  (%r9), %xmm3, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    add     $16, %r8
    add     $16, %r9
    dec     %rax
    jnz     .Ldot2

.Ldot_rem:
    mov     %r13, %rax
    and     $1, %rax
    jz      .Ldot_done

.Ldot1:
    vmovsd  (%r9), %xmm3
    vmulsd  (%r8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Ldot1

.Ldot_done:
    // Reduce xmm2 (2 partial sums) to a single scalar in xmm3[0]
    vhaddpd %xmm2, %xmm2, %xmm3
    // xmm3[0] now holds the full dot product

    // C[i][j] = alpha * dot + beta * C[i][j]
    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  (%rcx, %rbp, 8), %xmm1, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, (%rcx, %rbp, 8)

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
