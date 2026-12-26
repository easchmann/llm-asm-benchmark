.code64
.text
.globl gesummv
.type gesummv, @function

gesummv:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $128, %rsp

    # Save callee-saved XMM registers (xmm0-xmm5)
    movaps %xmm0, (%rsp)
    movaps %xmm1, 16(%rsp)
    movaps %xmm2, 32(%rsp)
    movaps %xmm3, 48(%rsp)
    movaps %xmm4, 64(%rsp)
    movaps %xmm5, 80(%rsp)

    mov    %rdi, %r12          # r12 = n
    mov    %rsi, %r13          # r13 = A
    mov    %rdx, %r14          # r14 = B
    mov    %rcx, %rbx          # rbx = tmp
    mov    %r8, %r15          # r15 = x
                              # r9 = y

    test   %r12, %r12
    jle    .Ldone

.Louter:
    mov    %r13, %rax          # rax = A row pointer
    mov    %r14, %rcx          # rcx = B row pointer
    mov    %r15, %rdx          # rdx = x pointer
    mov    %r12, %rsi          # rsi = n

    vpxor  %ymm0, %ymm0, %ymm0
    vpxor  %ymm1, %ymm1, %ymm1
    vpxor  %ymm2, %ymm2, %ymm2
    vpxor  %ymm3, %ymm3, %ymm3

    mov    %rsi, %r8
    shr    $3, %r8
    and    $7, %rsi

    test   %r8, %r8
    jz     .Ltail

.Linner:
    vmovupd (%rax), %ymm4
    vmulpd  (%rdx), %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd (%rcx), %ymm4
    vmulpd  (%rdx), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 32(%rax), %ymm4
    vmulpd  32(%rdx), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 32(%rcx), %ymm4
    vmulpd  32(%rdx), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add    $64, %rax
    add    $64, %rcx
    add    $64, %rdx
    dec    %r8
    jnz    .Linner

.Ltail:
    xorpd  %xmm4, %xmm4
    xorpd  %xmm5, %xmm5

    test   %rsi, %rsi
    jz     .Lsum

.Ltail_iter:
    movsd  (%rax), %xmm6
    mulsd  (%rdx), %xmm6
    addsd  %xmm6, %xmm4

    movsd  (%rcx), %xmm6
    mulsd  (%rdx), %xmm6
    addsd  %xmm6, %xmm5

    add    $8, %rax
    add    $8, %rcx
    add    $8, %rdx
    dec    %rsi
    jnz    .Ltail_iter

.Lsum:
    # Horizontal sum of A dot product
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0

    # Horizontal sum of B dot product
    vaddpd       %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2

    vzeroupper

    # Finish A horizontal sum: xmm0 = [s0, s1, s2, s3] -> s0+s1+s2+s3
    movlhps  %xmm0, %xmm1
    addpd    %xmm1, %xmm0
    unpckhpd %xmm0, %xmm1
    addsd    %xmm1, %xmm0
    addsd    %xmm4, %xmm0

    # Finish B horizontal sum: xmm2 = [s0, s1, s2, s3] -> s0+s1+s2+s3
    movlhps  %xmm2, %xmm3
    addpd    %xmm3, %xmm2
    unpckhpd %xmm2, %xmm3
    addsd    %xmm3, %xmm2
    addsd    %xmm5, %xmm2

    # y[i] = alpha * A_sum + beta * B_sum
    movsd    (%rsp), %xmm4
    mulsd    %xmm0, %xmm4
    movsd    16(%rsp), %xmm5
    mulsd    %xmm2, %xmm5
    addsd    %xmm5, %xmm4

    movsd    %xmm4, (%r9)         # store y[i]
    movsd    %xmm0, (%rbx)        # store tmp[i]

    # Advance to next row
    mov     %r12, %rax
    shl     $3, %rax
    add     %rax, %r13
    add     %rax, %r14
    add     $8, %r9
    add     $8, %rbx
    dec     %r12
    jnz     .Louter

.Ldone:
    vzeroupper
    # Restore callee-saved XMM registers
    movaps (%rsp), %xmm0
    movaps 16(%rsp), %xmm1
    movaps 32(%rsp), %xmm2
    movaps 48(%rsp), %xmm3
    movaps 64(%rsp), %xmm4
    movaps 80(%rsp), %xmm5
    add    $128, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.size gesummv, . - gesummv
.section .note.GNU-stack,"",@progbits
