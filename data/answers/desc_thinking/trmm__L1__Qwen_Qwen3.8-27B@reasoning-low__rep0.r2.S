.globl trmm
.type trmm, @function

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B

    # Row strides in bytes
    mov %r13, %r11
    shl $3, %r11        # r11 = n * 8 (B row stride)
    mov %r12, %r10
    shl $3, %r10        # r10 = m * 8 (A row stride)

    # Broadcast alpha to ymm2
    vbroadcastsd %xmm0, %ymm2

    xor %rax, %rax      # i = 0

.Louter:
    cmp %rax, %r12
    jge .Ldone

    # r8 = num_k = m - 1 - i
    mov %r12, %r8
    sub %rax, %r8
    dec %r8

    xor %rcx, %rcx      # j = 0

    # --- Vector loop: 4 columns at a time ---
    cmp $4, %r13
    jb .Lscalar

.Lvec:
    # Check if j + 4 <= n (i.e., n >= j+4)
    lea 4(%rcx), %r9    # r9 = j + 4
    cmp %r13, %r9       # compare: n - (j+4)
    jb .Lvec_done       # if n < j+4, not enough columns for vector

    # r9 = &B[i*n + j]
    mov %rax, %r9
    imul %r13, %r9
    add %rcx, %r9
    shl $3, %r9
    add %r15, %r9

    vmovupd (%r9), %ymm0

    # K loop
    test %r8, %r8
    jz .Lstore_vec

    # A pointer: &A[(i+1)*m + i]
    lea 1(%rax), %rbx
    imul %r12, %rbx
    add %rax, %rbx
    shl $3, %rbx
    add %r14, %rbx

    # B pointer: &B[(i+1)*n + j]
    add %r11, %r9

    mov %r8, %rdx       # k counter

.Lk_vec:
    movsd (%rbx), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd (%r9), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add %r10, %rbx
    add %r11, %r9
    dec %rdx
    jne .Lk_vec

.Lstore_vec:
    vmulpd %ymm2, %ymm0, %ymm0

    # Recompute &B[i*n + j] for store
    mov %rax, %r9
    imul %r13, %r9
    add %rcx, %r9
    shl $3, %r9
    add %r15, %r9
    vmovupd %ymm0, (%r9)

    add $4, %rcx
    jmp .Lvec

.Lvec_done:
    # Fall through to scalar tail

.Lscalar:
    cmp %rcx, %r13
    jae .Lnext_i

.Lscalar_loop:
    # r9 = &B[i*n + j]
    mov %rax, %r9
    imul %r13, %r9
    add %rcx, %r9
    shl $3, %r9
    add %r15, %r9

    movsd (%r9), %xmm1

    test %r8, %r8
    jz .Lstore_scalar

    # A pointer: &A[(i+1)*m + i]
    lea 1(%rax), %rbx
    imul %r12, %rbx
    add %rax, %rbx
    shl $3, %rbx
    add %r14, %rbx

    # B pointer: &B[(i+1)*n + j]
    add %r11, %r9

    mov %r8, %rdx       # k counter

.Lk_scalar:
    movsd (%rbx), %xmm3
    mulsd (%r9), %xmm3
    addsd %xmm3, %xmm1
    add %r10, %rbx
    add %r11, %r9
    dec %rdx
    jne .Lk_scalar

.Lstore_scalar:
    mulsd %xmm2, %xmm1

    # Recompute &B[i*n + j] for store
    mov %rax, %r9
    imul %r13, %r9
    add %rcx, %r9
    shl $3, %r9
    add %r15, %r9
    movsd %xmm1, (%r9)

    add $1, %rcx
    jmp .Lscalar

.Lnext_i:
    inc %rax
    jmp .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size trmm, .-trmm
