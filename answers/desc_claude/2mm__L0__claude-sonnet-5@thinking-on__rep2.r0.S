    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Load stack arguments (B, C, D) before touching rsp
    movq 8(%rsp), %r10     # B
    movq 16(%rsp), %r11    # C
    movq 24(%rsp), %rax    # D

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp          # locals: [0]=nl, [8]=C, [16]=D

    mov  %rcx, 0(%rsp)      # save nl
    mov  %r11, 8(%rsp)      # save C
    mov  %rax, 16(%rsp)     # save D

    mov  %rdi, %r12         # ni
    mov  %rsi, %r13         # nj
    mov  %rdx, %r14         # nk
    mov  %r8,  %rbx         # tmp
    mov  %r9,  %rbp         # A
    mov  %r10, %r15         # B

    movapd %xmm0, %xmm8     # alpha persistent
    movapd %xmm1, %xmm9     # beta persistent

    # ---------- Loop 1: tmp = alpha * A * B ----------
    lea  (,%r13,8), %r8     # r8 = nj*8  (B row stride in bytes)

    xor  %r9, %r9           # i = 0
.L1_i:
    cmp  %r12, %r9
    jge  .L1_i_end

    mov  %r9, %rax
    imul %r14, %rax         # i*nk
    lea  (%rbp, %rax, 8), %rdi   # rdi = &A[i*nk]

    mov  %r9, %rax
    imul %r13, %rax         # i*nj
    lea  (%rbx, %rax, 8), %rsi   # rsi = &tmp[i*nj]

    xor  %r10, %r10         # j = 0
.L1_j:
    cmp  %r13, %r10
    jge  .L1_j_end

    xorpd %xmm0, %xmm0      # sum = 0
    xor  %r11, %r11         # k = 0
    lea  (%r15, %r10, 8), %rdx   # &B[0*nj + j]
.L1_k:
    cmp  %r14, %r11
    jge  .L1_k_end

    movsd (%rdi, %r11, 8), %xmm1   # A[i*nk+k]
    mulsd %xmm8, %xmm1             # alpha * A[..]
    movsd (%rdx), %xmm2            # B[k*nj+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    add  %r8, %rdx          # advance to next row in B
    inc  %r11
    jmp  .L1_k
.L1_k_end:
    movsd %xmm0, (%rsi, %r10, 8)   # tmp[i*nj+j] = sum

    inc  %r10
    jmp  .L1_j
.L1_j_end:
    inc  %r9
    jmp  .L1_i
.L1_i_end:

    # ---------- Restore nl, C, D for loop 2 ----------
    mov  0(%rsp), %r14      # nl
    mov  8(%rsp), %rbp      # C
    mov  16(%rsp), %r15     # D

    # ---------- Loop 2: D = beta*D + tmp * C ----------
    lea  (,%r14,8), %r8     # r8 = nl*8 (C row stride in bytes)

    xor  %r9, %r9           # i = 0
.L2_i:
    cmp  %r12, %r9
    jge  .L2_i_end

    mov  %r9, %rax
    imul %r13, %rax         # i*nj
    lea  (%rbx, %rax, 8), %rsi   # rsi = &tmp[i*nj]

    mov  %r9, %rax
    imul %r14, %rax         # i*nl
    lea  (%r15, %rax, 8), %rdi  # rdi = &D[i*nl]

    xor  %r10, %r10         # j = 0
.L2_j:
    cmp  %r14, %r10
    jge  .L2_j_end

    movsd (%rdi, %r10, 8), %xmm0   # D[i*nl+j]
    mulsd %xmm9, %xmm0              # *= beta

    xor  %r11, %r11         # k = 0
    lea  (%rbp, %r10, 8), %rdx     # &C[0*nl + j]
.L2_k:
    cmp  %r13, %r11
    jge  .L2_k_end

    movsd (%rsi, %r11, 8), %xmm1   # tmp[i*nj+k]
    movsd (%rdx), %xmm2            # C[k*nl+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    add  %r8, %rdx          # advance to next row in C
    inc  %r11
    jmp  .L2_k
.L2_k_end:
    movsd %xmm0, (%rdi, %r10, 8)   # D[i*nl+j] = sum

    inc  %r10
    jmp  .L2_j
.L2_j_end:
    inc  %r9
    jmp  .L2_i
.L2_i_end:

    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size mm2, .-mm2
