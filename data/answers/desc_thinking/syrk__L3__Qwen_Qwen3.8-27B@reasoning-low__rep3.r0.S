    .globl syrk
    .type syrk, @function

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = m
    mov %rdx, %r14      # r14 = C base
    mov %rcx, %r15      # r15 = A base
    # xmm0 = alpha, xmm1 = beta

    xor %rdi, %rdi      # i = 0

.Louter:
    cmp %rdi, %r12
    jge .Ldone

    # rbx = &A[i][0]
    mov %rdi, %r10
    imul %r13, %r10
    lea (%r15, %r10, 8), %rbx

    # r9 = &C[i][0]
    mov %rdi, %r9
    imul %r12, %r9
    lea (%r14, %r9, 8), %r9

    xor %rsi, %rsi      # j = 0

.Linner:
    cmp %rsi, %rdi
    jg .Lnext_i

    # r8 = &A[j][0]
    mov %rsi, %r8
    imul %r13, %r8
    lea (%r15, %r8, 8), %r8

    # ---- Dot product of row i and row j of A ----
    vpxor %ymm2, %ymm2, %ymm2
    xor %rax, %rax

.Ldot_main:
    lea (%rax, $4), %rcx
    cmp %rcx, %r13
    jb .Ldot_tail

    vmovupd (%rbx, %rax, 8), %ymm3
    vmovupd (%r8, %rax, 8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $4, %rax
    jmp .Ldot_main

.Ldot_tail:
    mov %r13, %rcx
    sub %rax, %rcx
    test %rcx, %rcx
    jz .Ldot_combine

.Ldot_tail_loop:
    vmovsd (%rbx, %rax, 8), %xmm3
    vmovsd (%r8, %rax, 8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vextractf128 $0, %ymm2, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vinsertf128 $0, %xmm5, %ymm2, %ymm2
    add $1, %rax
    dec %rcx
    jnz .Ldot_tail_loop

.Ldot_combine:
    # Horizontal sum: ymm2 = [s0, s1, s2, s3] -> s0+s1+s2+s3
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2       # xmm2 = [s0+s2, s1+s3]
    vpermilpd $1, %xmm2, %xmm3       # xmm3 = [s1+s3, s0+s2]
    vaddsd %xmm3, %xmm2, %xmm2       # xmm2[0] = s0+s1+s2+s3

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd (%r9, %rsi, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4       # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2       # alpha * dot
    vaddsd %xmm2, %xmm4, %xmm4       # sum
    vmovsd %xmm4, (%r9, %rsi, 8)

    inc %rsi
    jmp .Linner

.Lnext_i:
    inc %rdi
    jmp .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size syrk, .-syrk
