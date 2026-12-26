    .text
    .globl atax
    .type atax, @function
atax:
    # System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12           # r12 = m
    mov     %rsi, %r13           # r13 = n
    mov     %rdx, %r14           # r14 = A
    mov     %rcx, %r15           # r15 = x
    mov     %r8,  %rbx           # rbx = y
    mov     %r9,  %r11           # r11 = tmp

    vxorpd  %ymm0, %ymm0, %ymm0

    # -------- zero y (n doubles) --------
    mov     %rbx, %rdi
    mov     %r13, %rcx
.Lzy_v:
    cmp     $4, %rcx
    jb      .Lzy_s
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .Lzy_v
.Lzy_s:
    test    %rcx, %rcx
    jz      .Lzy_done
    movq    $0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jmp     .Lzy_s
.Lzy_done:

    # -------- zero tmp (m doubles) --------
    mov     %r11, %rdi
    mov     %r12, %rcx
.Lzt_v:
    cmp     $4, %rcx
    jb      .Lzt_s
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    sub     $4, %rcx
    jmp     .Lzt_v
.Lzt_s:
    test    %rcx, %rcx
    jz      .Lzt_done
    movq    $0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jmp     .Lzt_s
.Lzt_done:

    # =====================================================================
    # Pass 1: tmp[i] = dot(A row i, x),  i = 0..m-1
    # =====================================================================
    xor     %r10, %r10            # i = 0
.Lp1_row:
    cmp     %r12, %r10
    jae     .Lp2_init

    # rsi = &A[i][0]
    mov     %r10, %rdi
    imul    %r13, %rdi
    lea     (%r14, %rdi, 8), %rsi
    mov     %r15, %rax            # rax = &x[0]
    mov     %r13, %rcx            # rcx = n

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    cmp     $8, %rcx
    jb      .Lp1_tail

.Lp1_v8:
    vmovupd (%rsi), %ymm2
    vmulpd  (%rax), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm3
    vmulpd  32(%rax), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $64, %rsi
    add     $64, %rax
    sub     $8, %rcx
    cmp     $8, %rcx
    jae     .Lp1_v8

.Lp1_tail:
    cmp     $4, %rcx
    jb      .Lp1_reduce
    vmovupd (%rsi), %ymm2
    vmulpd  (%rax), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rsi
    add     $32, %rax
    sub     $4, %rcx

.Lp1_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    test    %rcx, %rcx
    jz      .Lp1_store
.Lp1_sc:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rax
    dec     %rcx
    jnz     .Lp1_sc

.Lp1_store:
    vmovsd  %xmm0, (%r11, %r10, 8)
    inc     %r10
    jmp     .Lp1_row

    # =====================================================================
    # Pass 2: y[j] = sum_i A[i][j] * tmp[i],  j = 0..n-1
    # A[i][j] = A + (i*n + j)*8.  Stride between rows = n*8.
    # =====================================================================
.Lp2_init:
    xor     %r10, %r10            # j = 0
.Lp2_col:
    cmp     %r13, %r10
    jae     .Ldone

    lea     (%r14, %r10, 8), %rsi  # rsi = &A[0][j]
    mov     %r11, %rax             # rax = &tmp[0]
    mov     %r12, %rcx             # rcx = m
    mov     %r13, %rdx             # rdx = n (row stride in doubles)

    vxorpd  %xmm0, %xmm0, %xmm0    # acc

    cmp     $2, %rcx
    jb      .Lp2_tail

.Lp2_pair:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    lea     (%rsi, %rdx, 8), %rsi
    add     $8, %rax
    vmovsd  (%rsi), %xmm3
    vmulsd  (%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    lea     (%rsi, %rdx, 8), %rsi
    add     $8, %rax
    sub     $2, %rcx
    cmp     $2, %rcx
    jae     .Lp2_pair

.Lp2_tail:
    test    %rcx, %rcx
    jz      .Lp2_store
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Lp2_store:
    vmovsd  %xmm0, (%rbx, %r10, 8)
    inc     %r10
    jmp     .Lp2_col

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax
