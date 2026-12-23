    .text
    .p2align 4
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    vbroadcastsd %xmm0, %ymm15          # %ymm15 = alpha broadcast (4x)

    mov     %rsi, %r12
    shl     $3, %r12                    # %r12 = 8*n  (B row stride, bytes)
    mov     %rdi, %r13
    shl     $3, %r13                    # %r13 = 8*m  (A row stride, bytes)
    mov     %rsi, %r14
    and     $-4, %r14                   # %r14 = n & ~3

    xor     %r8, %r8                    # %r8 = i

.Li_loop:
    # %rbx = &B[i*n]  (row i of B)
    mov     %r8, %rbx
    imul    %r12, %rbx
    add     %rcx, %rbx

    xor     %r10, %r10                  # %r10 = j (column index)

.Lblk:
    cmp     %r14, %r10
    jae     .Ltail

    # %rax = &A[(i+1)*m + i]
    mov     %r8, %rax
    imul    %rdi, %rax                  # i*m
    add     %rdi, %rax                  # (i+1)*m
    add     %r8, %rax                   # (i+1)*m + i
    shl     $3, %rax
    add     %rdx, %rax

    # Load 4 accumulators with B[i][j..j+15]
    vmovupd (%rbx,%r10,8), %ymm0
    vmovupd 32(%rbx,%r10,8), %ymm1
    vmovupd 64(%rbx,%r10,8), %ymm2
    vmovupd 96(%rbx,%r10,8), %ymm3

    # %r11 = &B[(i+1)*n + j]
    lea     (%rbx,%r12,1), %r11
    lea     (%r11,%r10,8), %r11

    mov     %rdi, %r9
    sub     %r8, %r9                    # %r9 = m - i - 1 (number of k rows)
    test    %r9, %r9
    jz      .Lk_done
    .p2align 4
.Lk:
    vbroadcastsd (%rax), %ymm4           # coef = A[k*m+i]
    vmovupd (%r11), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 32(%r11), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%r11), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd 96(%r11), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     %r13, %rax                  # next A column element
    add     %r12, %r11                  # next B row
    dec     %r9
    jnz     .Lk
.Lk_done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rbx,%r10,8)
    vmovupd %ymm1, 32(%rbx,%r10,8)
    vmovupd %ymm2, 64(%rbx,%r10,8)
    vmovupd %ymm3, 96(%rbx,%r10,8)

    add     $4, %r10
    jmp     .Lblk

.Ltail:
    cmp     %rsi, %r10
    jae     .Li_next

.Ltj:
    # %rax = &A[(i+1)*m + i]
    mov     %r8, %rax
    imul    %rdi, %rax
    add     %rdi, %rax
    add     %r8, %rax
    shl     $3, %rax
    add     %rdx, %rax

    vmovsd  (%rbx,%r10,8), %xmm1        # acc = B[i][j]

    # %r11 = &B[(i+1)*n + j]
    lea     (%rbx,%r12,1), %r11
    lea     (%r11,%r10,8), %r11

    mov     %rdi, %r9
    sub     %r8, %r9                    # %r9 = m - i - 1
    test    %r9, %r9
    jz      .Ltk_done
.Ltk:
    vmovsd  (%r11), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2        # A[k*m+i] * B[k][j]
    vaddsd  %xmm2, %xmm1, %xmm1
    add     %r13, %rax
    add     %r12, %r11
    dec     %r9
    jnz     .Ltk
.Ltk_done:
    vmulsd  %xmm15, %xmm1, %xmm1        # scale by alpha
    vmovsd  %xmm1, (%rbx,%r10,8)

    inc     %r10
    cmp     %rsi, %r10
    jb      .Ltj

.Li_next:
    inc     %r8
    cmp     %rdi, %r8
    jb      .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.Lend:
    .size trmm, .Lend-trmm
