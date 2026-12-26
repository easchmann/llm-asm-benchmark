    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12         # n
    movq    %rsi, %r13         # m
    # rdx = C, rcx = A
    vmovapd %xmm0, %xmm15      # alpha
    vmovapd %xmm1, %xmm14      # beta
    vzeroupper

    xorq    %r14, %r14         # i = 0
.loop_i:
    cmpq    %r12, %r14
    jge     .done

    # r15 = &C[i][0]
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%rdx, %rax, 8), %r15

    # rbx = &A[i][0]
    movq    %r14, %rax
    imulq   %r13, %rax
    leaq    (%rcx, %rax, 8), %rbx

    xorq    %r11, %r11         # j = 0
.loop_j:
    cmpq    %r14, %r11
    jg      .next_i

    # r10 = &A[j][0]
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%rcx, %rax, 8), %r10

    # dot = sum_k A[i][k]*A[j][k]
    vpxord  %ymm9, %ymm9, %ymm9
    movq    %rbx, %rsi         # pi
    movq    %r10, %rdi         # pj

    movq    %r13, %r8
    andq    $-8, %r8
    testq   %r8, %r8
    jz      .vec_done
.vec:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm9, %ymm9
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $8, %r8
    jnz     .vec
.vec_done:
    movq    %r13, %r8
    andq    $7, %r8
    testq   %r8, %r8
    jz      .reduce
.tail:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r8
    jnz     .tail
.reduce:
    vextractf128 $1, %ymm9, %xmm1
    vaddpd  %xmm9, %xmm1, %xmm9
    vunpckhpd %xmm9, %xmm9, %xmm1
    vaddsd  %xmm1, %xmm9, %xmm9
    vmulsd  %xmm15, %xmm9, %xmm9    # alpha * dot

    vmovsd  (%r15, %r11, 8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1    # beta * C[i][j]
    vaddsd  %xmm1, %xmm9, %xmm9
    vmovsd  %xmm9, (%r15, %r11, 8)

    incq    %r11
    jmp     .loop_j

.next_i:
    incq    %r14
    jmp     .loop_i

.done:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
