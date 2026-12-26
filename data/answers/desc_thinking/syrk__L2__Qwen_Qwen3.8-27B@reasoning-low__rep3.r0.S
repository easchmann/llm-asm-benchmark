    .file   "syrk.s"
    .text
    .globl  syrk
    .type   syrk, @function
    .size   syrk, .-syrk

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14       # r14 = n
    movq    %rsi, %r15       # r15 = m
    movq    %r8,  %r12       # r12 = C
    movq    %r9,  %r13       # r13 = A

    movsd   %rdx, %xmm0      # xmm0 = alpha
    movsd   %rcx, %xmm1      # xmm1 = beta

    xorl    %r10d, %r10d     # i = 0
.Louter:
    cmpq    %r14, %r10
    jge     .Ldone

    xorl    %r11d, %r11d     # j = 0
.Linner:
    cmpq    %r10, %r11
    jg      .Lnext_i

    # Compute pointers to row i and row j of A
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r13, %rax, 8), %rax      # rax = &A[i][0]

    movq    %r11, %rbx
    imulq   %r15, %rbx
    leaq    (%r13, %rbx, 8), %rbx      # rbx = &A[j][0]

    # Vectorized dot product: m/4 chunks of 4 doubles
    movq    %r15, %r8
    shrq    $2, %r8                      # r8 = m / 4
    movq    %r15, %r9
    andq    $3, %r9                      # r9 = m % 4

    vxorpd  %ymm2, %ymm2, %ymm2
.Ldot_vec:
    testq   %r8, %r8
    jz      .Ldot_horiz
    vmovupd (%rax), %ymm3
    vmulpd  (%rbx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rax
    addq    $32, %rbx
    decq    %r8
    jmp     .Ldot_vec

.Ldot_horiz:
    # Horizontal sum of ymm2 [a,b,c,d] -> scalar
    vextractf128 $1, %ymm2, %xmm3        # xmm3 = [c, d]
    vmovlpd     %ymm2, %xmm4             # xmm4 = [a, b]
    vaddpd      %xmm3, %xmm4, %xmm4      # xmm4 = [a+c, b+d]
    vshufpd     $11, %xmm4, %xmm3, %xmm3 # xmm3 = [b+d, a+c]
    vaddpd      %xmm3, %xmm4, %xmm4      # xmm4 = [sum, sum]

    # Scalar remainder (at most 3 elements)
    testq   %r9, %r9
    jz      .Lstore
    movsd   (%rax), %xmm2
    movsd   (%rbx), %xmm3
    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    addq    $8, %rax
    addq    $8, %rbx
    decq    %r9
    testq   %r9, %r9
    jz      .Lstore
    movsd   (%rax), %xmm2
    movsd   (%rbx), %xmm3
    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    addq    $8, %rax
    addq    $8, %rbx
    decq    %r9
    testq   %r9, %r9
    jz      .Lstore
    movsd   (%rax), %xmm2
    movsd   (%rbx), %xmm3
    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4

.Lstore:
    # C[i][j] = alpha * dot + beta * C[i][j]
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r11, %rax
    leaq    (%r12, %rax, 8), %rax        # rax = &C[i][j]

    movsd   (%rax), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2          # beta * C[i][j]
    vmulpd  %xmm0, %xmm4, %xmm3          # alpha * dot
    vaddpd  %xmm2, %xmm3, %xmm2          # alpha*dot + beta*C[i][j]
    movsd   %xmm2, (%rax)

    incq    %r11
    jmp     .Linner
.Lnext_i:
    incq    %r10
    jmp     .Louter
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
