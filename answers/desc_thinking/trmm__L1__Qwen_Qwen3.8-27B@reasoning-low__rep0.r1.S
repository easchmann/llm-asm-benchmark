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

    mov %rdi, %r8       # m
    mov %rsi, %r9       # n
    mov %rdx, %r10      # A
    mov %rcx, %r11      # B
    # %xmm0 = alpha

    # Strides in bytes
    mov %r9, %r13
    shl $3, %r13        # r13 = n*8
    mov %r8, %r15
    shl $3, %r15        # r15 = m*8

    # Broadcast alpha to ymm2
    vbroadcastsd %xmm0, %ymm2

    xor %rax, %rax      # i = 0

.Louter:
    cmp %rax, %r8
    jge .Ldone

    # r12 = num_k = m - 1 - i
    mov %r8, %r12
    sub %rax, %r12
    dec %r12

    xor %rcx, %rcx      # j = 0

    # --- Vector loop: 4 columns at a time ---
    cmp $4, %r9
    jb .Lscalar

.Lvec:
    # Check j + 4 <= n
    lea 4(%rcx), %rdx
    cmp %rdx, %r9
    ja .Lvec_done

    # rdx = &B[i*n + j]
    mov %rax, %rdx
    imul %r9, %rdx
    add %rcx, %rdx
    shl $3, %rdx
    add %r11, %rdx

    vmovupd (%rdx), %ymm0

    # K loop
    test %r12, %r12
    jle .Lstore_vec

    # A pointer: &A[(i+1)*m + i]
    lea 1(%rax), %r14
    imul %r8, %r14
    add %rax, %r14
    shl $3, %r14
    add %r10, %r14

    # B pointer: &B[(i+1)*n + j]
    mov %rdx, %rbx
    add %r13, %rbx

    mov %r12, %rdx      # k counter

.Lk:
    movsd (%r14), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd (%rbx), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add %r15, %r14
    add %r13, %rbx
    dec %rdx
    jne .Lk

.Lstore_vec:
    vmulpd %ymm2, %ymm0, %ymm0

    # Recompute &B[i*n + j] for store
    mov %rax, %rdx
    imul %r9, %rdx
    add %rcx, %rdx
    shl $3, %rdx
    add %r11, %rdx
    vmovupd %ymm0, (%rdx)

    add $4, %rcx
    jmp .Lvec

.Lvec_done:
    # Fall through to scalar tail

.Lscalar:
    cmp %rcx, %r9
    jae .Lnext_i

.Lscalar_loop:
    cmp %rcx, %r9
    jae .Lnext_i

    # rdx = &B[i*n + j]
    mov %rax, %rdx
    imul %r9, %rdx
    add %rcx, %rdx
    shl $3, %rdx
    add %r11, %rdx

    movsd (%rdx), %xmm1

    test %r12, %r12
    jle .Lstore_scalar

    # A pointer: &A[(i+1)*m + i]
    lea 1(%rax), %r14
    imul %r8, %r14
    add %rax, %r14
    shl $3, %r14
    add %r10, %r14

    # B pointer: &B[(i+1)*n + j]
    mov %rdx, %rbx
    add %r13, %rbx

    mov %r12, %rdx      # k counter

.Lscalar_k:
    movsd (%r14), %xmm3
    mulsd (%rbx), %xmm3
    addsd %xmm3, %xmm1
    add %r15, %r14
    add %r13, %rbx
    dec %rdx
    jne .Lscalar_k

.Lstore_scalar:
    mulsd %xmm2, %xmm1

    # Recompute &B[i*n + j] for store
    mov %rax, %rdx
    imul %r9, %rdx
    add %rcx, %rdx
    shl $3, %rdx
    add %r11, %rdx
    movsd %xmm1, (%rdx)

    add $1, %rcx
    jmp .Lscalar_loop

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
