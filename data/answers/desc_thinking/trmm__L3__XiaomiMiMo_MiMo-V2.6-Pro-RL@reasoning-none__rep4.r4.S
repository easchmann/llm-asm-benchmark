    .text
    .globl trmm
    .type trmm, @function

trmm:
    # SysV ABI: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    test    %rdi, %rdi
    jle     .Lreturn
    test    %rsi, %rsi
    jle     .Lreturn

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B

    vzeroupper

    # Broadcast alpha: ymm0 (4-wide), xmm8 (2-wide), xmm9 (1-wide)
    vbroadcastsd %xmm0, %ymm0
    vmovsd  %xmm0, %xmm8, %xmm8     # xmm8 = alpha, alpha (for 2-wide use first lane)
    vmovsd  %xmm0, %xmm9, %xmm9     # xmm9 = scalar alpha

    xor     %r12, %r12          # r12 = i

.Li_loop:
    cmp     %rdi, %r12
    jge     .Li_done

    xor     %r13, %r13          # r13 = j

.Lj_loop:
    mov     %rsi, %rax
    sub     %r13, %rax          # rax = n - j
    cmp     $4, %rax
    jl      .Lj_lt4

    # ---- Process 4 columns at once ----
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    lea     (%r15, %rax, 8), %rbp   # rbp = &B[i][j]

    vmovupd (%rbp), %ymm1           # ymm1 = B[i][j:j+4]

    # k loop
    lea     1(%r12), %r9        # r9 = k
.Lk4:
    cmp     %rdi, %r9
    jge     .Lk4_done

    # load A[k][i]
    mov     %r9, %rax
    imul    %rdi, %rax
    add     %r12, %rax
    vbroadcastsd (%r14, %rax, 8), %ymm2

    # load B[k][j:j+4]
    mov     %r9, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    vmovupd (%r15, %rax, 8), %ymm3

    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    inc     %r9
    jmp     .Lk4

.Lk4_done:
    vmulpd  %ymm0, %ymm1, %ymm1      # * alpha
    vmovupd %ymm1, (%rbp)

    add     $4, %r13
    jmp     .Lj_loop

.Lj_lt4:
    cmp     $2, %rax
    jl      .Lscalar

    # ---- Process 2 columns ----
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    lea     (%r15, %rax, 8), %rbp   # rbp = &B[i][j]

    vmovupd (%rbp), %xmm1

    lea     1(%r12), %r9
.Lk2:
    cmp     %rdi, %r9
    jge     .Lk2_done

    mov     %r9, %rax
    imul    %rdi, %rax
    add     %r12, %rax
    vbroadcastsd (%r14, %rax, 8), %xmm2

    mov     %r9, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    vmovupd (%r15, %rax, 8), %xmm3

    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1

    inc     %r9
    jmp     .Lk2

.Lk2_done:
    vmulpd  %xmm8, %xmm1, %xmm1
    vmovupd %xmm1, (%rbp)

    add     $2, %r13
    jmp     .Lj_loop

.Lscalar:
    cmp     %rsi, %r13
    jge     .Li_next

    # B[i][j]
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    vmovsd  (%r15, %rax, 8), %xmm1

    lea     1(%r12), %r9
.Lk1:
    cmp     %rdi, %r9
    jge     .Lk1_done

    mov     %r9, %rax
    imul    %rdi, %rax
    add     %r12, %rax
    vmovsd  (%r14, %rax, 8), %xmm2

    mov     %r9, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    vmovsd  (%r15, %rax, 8), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    inc     %r9
    jmp     .Lk1

.Lk1_done:
    vmulsd  %xmm9, %xmm1, %xmm1

    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r13, %rax
    vmovsd  %xmm1, (%r15, %rax, 8)

    inc     %r13
    jmp     .Lscalar

.Li_next:
    inc     %r12
    jmp     .Li_loop

.Li_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx

.Lreturn:
    ret

    .section .note.GNU-stack,"",@progbits
