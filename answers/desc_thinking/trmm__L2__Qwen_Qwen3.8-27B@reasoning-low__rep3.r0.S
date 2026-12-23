    .text
    .globl trmm
    .type trmm, @function
    .size trmm, .-trmm

trmm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14              # r14 = m
    mov %rsi, %r13              # r13 = n
    mov %rdx, %rbx              # rbx = A
    mov %rcx, %r12              # r12 = B
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha in all 8 lanes

    xor %r8d, %r8d              # r8 = i = 0
.Louter:
    # r8 = i; compute r10 = &B[i][0]
    mov %r13, %rax
    imul %rax, %r8              # rax = i * n
    lea (%r12, %rax, 8), %r10  # r10 = B + i*n*8

    xor %r9d, %r9d              # r9 = j0 = 0
.Lcol_group:
    mov %r13, %rax
    sub %r9, %rax               # rax = n - j0
    cmp $8, %rax
    jge .Lfull
    jmp .Ltail

.Lfull:
    # acc = B[i][j0 .. j0+7]
    vmovupd (%r10, %r9, 8), %ymm1

    lea 1(%r8), %r11            # r11 = k = i+1
.Lk_loop:
    cmp %r14, %r11
    jge .Lk_end

    # a = A[k*m + i]
    mov %r11, %rax
    imul %r14, %rax             # rax = k*m
    add %r8, %rax               # rax = k*m + i
    vmovsd (%rbx, %rax, 8), %xmm2

    # b = B[k*n + j0 .. j0+7]
    mov %r11, %rax
    imul %r13, %rax             # rax = k*n
    add %r9, %rax               # rax = k*n + j0
    vmovupd (%r12, %rax, 8), %ymm3

    # acc += a * b
    vbroadcastsd %xmm2, %ymm4   # ymm4 = a (broadcast)
    vmulpd %ymm3, %ymm4, %ymm3  # ymm3 = b * a
    vaddpd %ymm3, %ymm1, %ymm1  # ymm1 = acc + b*a

    inc %r11
    jmp .Lk_loop

.Lk_end:
    vmulpd %ymm0, %ymm1, %ymm1  # ymm1 *= alpha
    vmovupd %ymm1, (%r10, %r9, 8)

    add $8, %r9
    cmp %r13, %r9
    jb .Lcol_group

.Lnext_row:
    inc %r8
    cmp %r14, %r8
    jb .Louter

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Ltail:
    # rax = count (1-7)
    mov %rax, %r15              # r15 = count
    xor %r11d, %r11d            # r11 = col within tail
.Ltail_col:
    # col = j0 + r11; load B[i][col]
    mov %r9, %rax
    add %r11, %rax
    vmovsd (%r10, %rax, 8), %xmm1

    lea 1(%r8), %rdx            # rdx = k = i+1
.Ltail_k:
    cmp %r14, %rdx
    jge .Ltail_k_end

    # a = A[k*m + i]
    mov %rdx, %rax
    imul %r14, %rax
    add %r8, %rax
    vmovsd (%rbx, %rax, 8), %xmm2

    # b = B[k*n + j0 + col]
    mov %rdx, %rax
    imul %r13, %rax
    add %r9, %rax
    add %r11, %rax
    vmovsd (%r12, %rax, 8), %xmm3

    # xmm1 += a * b
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    inc %rdx
    jmp .Ltail_k

.Ltail_k_end:
    vmulsd %xmm0, %xmm1, %xmm1  # xmm1 *= alpha
    mov %r9, %rax
    add %r11, %rax
    vmovsd %xmm1, (%r10, %rax, 8)

    inc %r11
    cmp %r15, %r11
    jb .Ltail_col

    jmp .Lnext_row
