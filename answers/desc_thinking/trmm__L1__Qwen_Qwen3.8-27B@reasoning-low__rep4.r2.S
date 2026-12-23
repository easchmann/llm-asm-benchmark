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
    sub $8, %rsp            # maintain 16-byte stack alignment

    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B

    # Row strides in bytes
    mov %r13, %rbx
    shl $3, %rbx            # rbx = n * 8
    mov %r12, %r11
    shl $3, %r11            # r11 = m * 8

    # Broadcast alpha to ymm2
    vbroadcastsd %xmm0, %ymm2

    # Outer loop: i = 0 .. m-1
    xor %r8, %r8
.Lloop_i:
    cmp %r8, %r12
    jge .Ldone

    # j = 0
    xor %r9, %r9
.Lloop_j:
    cmp %r9, %r13
    jge .Lnext_i

    # remaining = n - j
    mov %r13, %rax
    sub %r9, %rax
    cmp $8, %rax
    jb  .Lscalar_chunk

    # ---- Vector chunk: 8 doubles ----
    # Compute B + i*n*8 + j*8
    mov %r8, %rax
    imul %rbx, %rax         # rax = i * n * 8
    add %r15, %rax          # rax = B + i*n*8
    mov %r9, %rcx
    shl $3, %rcx            # rcx = j * 8
    add %rcx, %rax          # rax = B + i*n*8 + j*8

    vmovupd (%rax), %ymm0   # ymm0 = B[i][j..j+7]

    # k = i+1
    mov %r8, %r10
    inc %r10

    # A_ptr = A + (i+1)*m*8 + i*8
    mov %r10, %rcx
    imul %r11, %rcx         # rcx = (i+1) * m * 8
    mov %r8, %rax
    shl $3, %rax            # rax = i * 8
    add %rax, %rcx          # rcx = (i+1)*m*8 + i*8
    add %r14, %rcx          # rcx = A + (i+1)*m*8 + i*8

    # B_ptr = B + (i+1)*n*8 + j*8
    mov %r10, %rdx
    imul %rbx, %rdx         # rdx = (i+1) * n * 8
    mov %r9, %rax
    shl $3, %rax            # rax = j * 8
    add %rax, %rdx          # rdx = (i+1)*n*8 + j*8
    add %r15, %rdx          # rdx = B + (i+1)*n*8 + j*8

.Lloop_k:
    cmp %r10, %r12
    jge .Lafter_k

    # Load A[k][i] and broadcast
    vmovsd (%rcx), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # ymm0 += A[k][i] * B[k][j..j+7]
    vmulpd (%rdx), %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # Advance pointers
    add %r11, %rcx
    add %rbx, %rdx
    inc %r10
    jmp .Lloop_k

.Lafter_k:
    # ymm0 *= alpha
    vmulpd %ymm2, %ymm0, %ymm0

    # Store B[i][j..j+7]
    mov %r8, %rax
    imul %rbx, %rax
    add %r15, %rax
    mov %r9, %rcx
    shl $3, %rcx
    add %rcx, %rax
    vmovupd %ymm0, (%rax)

    # j += 8
    add $8, %r9
    jmp .Lloop_j

    # ---- Scalar remainder: columns j .. n-1 (at most 7) ----
.Lscalar_chunk:
.Lscalar_col:
    # acc = B[i*n + j]
    mov %r8, %rax
    imul %r13, %rax         # rax = i * n
    add %r9, %rax           # rax = i*n + j
    mov %rax, %rcx
    shl $3, %rcx            # rcx = (i*n + j) * 8
    add %r15, %rcx          # rcx = &B[i][j]
    vmovsd (%rcx), %xmm3

    # k = i+1
    mov %r8, %r10
    inc %r10

    # A_ptr = A + (i+1)*m*8 + i*8
    mov %r10, %rax
    imul %r11, %rax         # rax = (i+1) * m * 8
    mov %r8, %rdx
    shl $3, %rdx            # rdx = i * 8
    add %rdx, %rax          # rax = (i+1)*m*8 + i*8
    add %r14, %rax          # rax = A + (i+1)*m*8 + i*8

    # B_ptr = B + (i+1)*n*8 + j*8
    mov %r10, %rcx
    imul %rbx, %rcx         # rcx = (i+1) * n * 8
    mov %r9, %rdx
    shl $3, %rdx            # rdx = j * 8
    add %rdx, %rcx          # rcx = (i+1)*n*8 + j*8
    add %r15, %rcx          # rcx = B + (i+1)*n*8 + j*8

.Lscalar_k:
    cmp %r10, %r12
    jge .Lscalar_after_k

    # xmm3 += A[k][i] * B[k][j]
    vmovsd (%rax), %xmm4
    vmulsd (%rcx), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    add %r11, %rax
    add %rbx, %rcx
    inc %r10
    jmp .Lscalar_k

.Lscalar_after_k:
    # xmm3 *= alpha
    vmulsd %xmm2, %xmm3, %xmm3

    # Store B[i][j]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    mov %rax, %rcx
    shl $3, %rcx
    add %r15, %rcx
    vmovsd %xmm3, (%rcx)

    inc %r9
    cmp %r9, %r13
    jne .Lscalar_col

    jmp .Lnext_i

.Lnext_i:
    inc %r8
    jmp .Lloop_i

.Ldone:
    vzeroupper
    add $8, %rsp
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
