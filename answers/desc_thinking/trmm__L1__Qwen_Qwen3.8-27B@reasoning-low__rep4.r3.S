    .text
    .globl trmm
    .type trmm, @function

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r8
    push %r9
    push %r10
    push %r11

    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B

    mov %r13, %rbx
    shl $3, %rbx            # rbx = n * 8 (B row stride)
    mov %r12, %r11
    shl $3, %r11            # r11 = m * 8 (A row stride)

    vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha broadcast to 4 lanes

    xor %r8, %r8            # i = 0
.Louter:
    cmp %r12, %r8
    jge .Lend

    xor %r9, %r9            # j = 0
.Lmid:
    cmp %r13, %r9
    jge .Lnext_i

    # remaining = n - j
    mov %r13, %rcx
    sub %r9, %rcx
    cmp $8, %rcx
    jb  .Ltail

    # ---- Vector chunk: 8 columns starting at j ----
    # &B[i][j] = B + i*n*8 + j*8
    mov %r8, %rax
    imul %rbx, %rax         # rax = i * n * 8
    mov %r9, %rcx
    shl $3, %rcx            # rcx = j * 8
    add %rcx, %rax          # rax = i*n*8 + j*8
    add %r15, %rax          # rax = &B[i][j]

    vmovupd (%rax), %ymm0   # ymm0 = B[i][j..j+7]

    # k = i + 1
    mov %r8, %r10
    inc %r10

    # A ptr: &A[i+1][i] = A + (i+1)*m*8 + i*8
    mov %r10, %rcx
    imul %r11, %rcx         # rcx = (i+1) * m * 8
    mov %r8, %rax
    shl $3, %rax            # rax = i * 8
    add %rax, %rcx          # rcx = (i+1)*m*8 + i*8
    add %r14, %rcx          # rcx = &A[i+1][i]

    # B ptr: &B[i+1][j] = B + (i+1)*n*8 + j*8
    mov %r10, %rax
    imul %rbx, %rax         # rax = (i+1) * n * 8
    mov %r9, %rdx
    shl $3, %rdx            # rdx = j * 8
    add %rdx, %rax          # rax = (i+1)*n*8 + j*8
    add %r15, %rax          # rax = &B[i+1][j]

    # k-loop: rcx = A ptr, rax = B ptr, r10 = k
.Lkloop:
    cmp %r12, %r10
    jge .Lkdone

    vmovsd (%rcx), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd (%rax), %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    add %r11, %rcx
    add %rbx, %rax
    inc %r10
    jmp .Lkloop

.Lkdone:
    vmulpd %ymm2, %ymm0, %ymm0  # ymm0 *= alpha

    # Store result to B[i][j]
    mov %r8, %rax
    imul %rbx, %rax
    mov %r9, %rcx
    shl $3, %rcx
    add %rcx, %rax
    add %r15, %rax
    vmovupd %ymm0, (%rax)

    add $8, %r9
    jmp .Lmid

    # ---- Scalar tail: columns j to n-1 ----
.Ltail:
    cmp %r13, %r9
    jge .Lnext_i

    # acc = B[i][j]
    mov %r8, %rax
    imul %rbx, %rax         # rax = i * n * 8
    mov %r9, %rcx
    shl $3, %rcx
    add %rcx, %rax          # rax = i*n*8 + j*8
    add %r15, %rax          # rax = &B[i][j]
    vmovsd (%rax), %xmm0    # xmm0 = B[i][j]

    # k = i + 1
    mov %r8, %r10
    inc %r10

    # A ptr: &A[i+1][i]
    mov %r10, %rcx
    imul %r11, %rcx
    mov %r8, %rax
    shl $3, %rax
    add %rax, %rcx
    add %r14, %rcx          # rcx = &A[i+1][i]

    # B ptr: &B[i+1][j]
    mov %r10, %rax
    imul %rbx, %rax
    mov %r9, %rdx
    shl $3, %rdx
    add %rdx, %rax
    add %r15, %rax          # rax = &B[i+1][j]

.Lskloop:
    cmp %r12, %r10
    jge .Lskdone

    vmovsd (%rcx), %xmm1
    vmulsd (%rax), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    add %r11, %rcx
    add %rbx, %rax
    inc %r10
    jmp .Lskloop

.Lskdone:
    vmulsd %xmm2, %xmm0, %xmm0  # xmm0 *= alpha

    # Store result to B[i][j]
    mov %r8, %rax
    imul %rbx, %rax
    mov %r9, %rcx
    shl $3, %rcx
    add %rcx, %rax
    add %r15, %rax
    vmovsd %xmm0, (%rax)

    inc %r9
    jmp .Ltail

.Lnext_i:
    inc %r8
    jmp .Louter

.Lend:
    vzeroupper
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size trmm, .-trmm
