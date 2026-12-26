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
    mov %rdx, %r14      # r14 = C
    mov %rcx, %r15      # r15 = A
    # xmm0 = alpha, xmm1 = beta

    xor %r10, %r10      # r10 = i = 0

.Louter:
    cmp %r12, %r10
    jge .Ldone

    # rbx = &A[i][0]
    mov %r10, %rax
    imul %r13, %rax
    lea (%r15, %rax, 8), %rbx

    # r11 = &C[i][0]
    mov %r10, %rax
    imul %r12, %rax
    lea (%r14, %rax, 8), %r11

    xor %r8, %r8        # r8 = j = 0

.Linner:
    cmp %r10, %r8
    jg .Lnext_i

    # r9 = &A[j][0]
    mov %r8, %rax
    imul %r13, %rax
    lea (%r15, %rax, 8), %r9

    # ---- Dot product of A[i][*] and A[j][*] ----
    vpxor %ymm2, %ymm2, %ymm2
    xor %rcx, %rcx

.Ldot_vec:
    mov %r13, %rdx
    sub %rcx, %rdx      # rdx = m - rcx (remaining elements)
    cmp $4, %rdx
    jb .Ldot_scalar     # if fewer than 4 remain, go to scalar

    vmovupd (%rbx, %rcx, 8), %ymm3
    vmovupd (%r9, %rcx, 8), %ymm4
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $4, %rcx
    jmp .Ldot_vec

.Ldot_scalar:
    mov %r13, %rdx
    sub %rcx, %rdx      # rdx = remaining elements
    jz .Ldot_sum

    xorpd %xmm5, %xmm5

.Ldot_scalar_loop:
    vmovsd (%rbx, %rcx, 8), %xmm3
    vmovsd (%r9, %rcx, 8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    add $1, %rcx
    dec %rdx
    jnz .Ldot_scalar_loop

    # Add scalar accumulator to ymm2[0]
    vextractf128 $0, %ymm2, %xmm3
    vaddsd %xmm5, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm2, %ymm2

.Ldot_sum:
    # Horizontal sum: ymm2 = [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = [a+c, b+d]
    vshufpd $1, %xmm2, %xmm2, %xmm3 # xmm3 = [b+d, a+c]
    vaddsd %xmm3, %xmm2, %xmm2      # xmm2[0] = a+b+c+d

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd (%r11, %r8, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4      # beta * C[i][j]
    vmulsd %xmm0, %xmm2, %xmm2      # alpha * dot
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r11, %r8, 8)

    inc %r8
    jmp .Linner

.Lnext_i:
    inc %r10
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
