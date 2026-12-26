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
    lea (%r13, %r13, 7), %rbx   # rbx = n * 8
    lea (%r12, %r12, 7), %r11   # r11 = m * 8

    # Broadcast alpha to ymm2 (xmm2 holds scalar alpha in low 64 bits)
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
    imul %rbx, %rax
    add %r15, %rax
    lea (%rax, %r9, 8), %rax
    vmovupd (%rax), %ymm0       # ymm0 = B[i][j..j+7]

    # k = i+1
    lea %r8, %r10
    inc %r10

    # A_ptr = A + (i+1)*m*8 + i*8
    mov %r10, %rcx
    imul %r11, %rcx
    lea (%rcx, %r8, 8), %rcx
    add %r14, %rcx

    # B_ptr = B + (i+1)*n*8 + j*8
    mov %r10, %rdx
    imul %rbx, %rdx
    lea (%rdx, %r9, 8), %rdx
    add %r15, %rdx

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
    lea (%rax, %r9, 8), %rax
    vmovupd %ymm0, (%rax)

    # j += 8
    add $8, %r9
    jmp .Lloop_j

    # ---- Scalar remainder: columns j .. n-1 (at most 7) ----
.Lscalar_chunk:
.Lscalar_col:
    # acc = B[i*n + r9]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    lea (%r15, %rax, 8), %rax
    vmovsd (%rax), %xmm3

    # k = i+1
    lea %r8, %r10
    inc %r10

    # A_ptr = A + (i+1)*m*8 + i*8
    mov %r10, %rcx
    imul %r11, %rcx
    lea (%rcx, %r8, 8), %rcx
    add %r14, %rcx

    # B_ptr = B + (i+1)*n*8 + r9*8
    mov %r10, %rdx
    imul %rbx, %rdx
    lea (%rdx, %r9, 8), %rdx
    add %r15, %rdx

.Lscalar_k:
    cmp %r10, %r12
    jge .Lscalar_after_k

    # xmm3 += A[k][i] * B[k][c]
    vmovsd (%rcx), %xmm4
    vmulsd (%rdx), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    add %r11, %rcx
    add %rbx, %rdx
    inc %r10
    jmp .Lscalar_k

.Lscalar_after_k:
    # xmm3 *= alpha
    vmulsd %xmm2, %xmm3, %xmm3

    # Store B[i][c]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    lea (%r15, %rax, 8), %rax
    vmovsd %xmm3, (%rax)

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
