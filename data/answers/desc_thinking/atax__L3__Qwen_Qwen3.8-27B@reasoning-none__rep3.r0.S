    .file   "atax.s"
    .text
    .globl  atax
    .type   atax, @function

atax:
    push    %rbp
    push    %r10
    push    %r11
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rdi, %r12      # m
    mov     %rsi, %r13      # n
    mov     %rdx, %r14      # A
    mov     %rcx, %r15      # x
    # r8 = y, r9 = tmp

    # Phase 1: tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    xor     %r11, %r11      # i = 0

.Lp1_outer:
    cmp     %r11, %r12
    jge     .Lp1_done

    xorpd   %xmm0, %xmm0    # sum = 0.0
    xor     %r10, %r10      # j = 0

.Lp1_inner:
    cmp     %r10, %r13
    jge     .Lp1_inner_done

    # Compute &A[i*n + j]
    mov     %r11, %rax      # rax = i
    mul     %r13             # rdx:rax = i * n (assume no overflow, rdx=0)
    add     %r10, %rax       # rax = i*n + j
    lea     (%r14, %rax, 8), %rax   # rax = &A[i*n+j]

    movsd   (%rax), %xmm1    # xmm1 = A[i*n+j]
    movsd   (%r15, %r10, 8), %xmm2  # xmm2 = x[j]
    mulsd   %xmm2, %xmm1     # xmm1 = A[i*n+j] * x[j]
    addsd   %xmm1, %xmm0     # xmm0 += product

    inc     %r10
    jmp     .Lp1_inner

.Lp1_inner_done:
    movsd   %xmm0, (%r9, %r11, 8)   # tmp[i] = sum
    inc     %r11
    jmp     .Lp1_outer

.Lp1_done:
    # Phase 2: y[i] = sum_{j=0}^{m-1} A[j*n + i] * tmp[j]
    # Note: A^T[i][j] = A[j][i] = A[j*n + i]
    xor     %r11, %r11      # i = 0 (index into y)

.Lp2_outer:
    cmp     %r11, %r13      # wait, y has n elements, so i goes 0..n-1
    jge     .Lp2_done

    xorpd   %xmm0, %xmm0    # sum = 0.0
    xor     %r10, %r10      # j = 0 (index into A rows and tmp)

.Lp2_inner:
    cmp     %r10, %r12      # j goes 0..m-1
    jge     .Lp2_inner_done

    # Compute &A[j*n + i]
    mov     %r10, %rax      # rax = j
    mul     %r13             # rdx:rax = j * n
    add     %r11, %rax       # rax = j*n + i
    lea     (%r14, %rax, 8), %rax   # rax = &A[j*n + i]

    movsd   (%rax), %xmm1    # xmm1 = A[j*n + i] = A^T[i][j]
    movsd   (%r9, %r10, 8), %xmm2  # xmm2 = tmp[j]
    mulsd   %xmm2, %xmm1     # xmm1 = A^T[i][j] * tmp[j]
    addsd   %xmm1, %xmm0     # xmm0 += product

    inc     %r10
    jmp     .Lp2_inner

.Lp2_inner_done:
    movsd   %xmm0, (%r8, %r11, 8)   # y[i] = sum
    inc     %r11
    jmp     .Lp2_outer

.Lp2_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %r11
    pop     %r10
    pop     %rbp
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
