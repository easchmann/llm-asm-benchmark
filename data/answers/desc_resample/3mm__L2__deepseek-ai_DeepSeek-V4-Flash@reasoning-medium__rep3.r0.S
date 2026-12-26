    .text
    .globl mm3

.macro matmul, rows, common, cols, p1, p2, pout
    xorl %eax, %eax                         # i = 0
.Lrow_\@:
    xorl %ecx, %ecx                         # j = 0
    mov \cols, %r11
    subq $4, %r11                           # r11 = cols - 4
    jl .Ltail_\@                            # if cols < 4, skip vector loop

.Lcol_\@:                                   # vector block for 4 columns
    vpxor %ymm0, %ymm0, %ymm0               # zero accumulator
    xorl %edx, %edx                         # k = 0
.Lk_\@:
    # a = A[i][k]
    mov %rax, %rsi
    imul \common, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    add \p1, %rsi
    vbroadcastsd (%rsi), %ymm1

    # b = B[k][j..j+3]
    mov %rdx, %rdi
    imul \cols, %rdi
    add %rcx, %rdi
    shl $3, %rdi
    add \p2, %rdi
    vmovupd (%rdi), %ymm2

    # acc += a * b
    vfmadd231pd %ymm1, %ymm2, %ymm0

    inc %rdx
    cmp \common, %rdx
    jl .Lk_\@

    # store result to out[i][j..j+3]
    mov %rax, %rsi
    imul \cols, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    add \pout, %rsi
    vmovupd %ymm0, (%rsi)

    add $4, %rcx
    cmp %r11, %rcx
    jle .Lcol_\@

.Ltail_\@:                                  # scalar tail for remaining columns
    cmp \cols, %rcx
    jge .Lnextrow_\@

.Ltail_j_\@:
    vxorpd %xmm0, %xmm0, %xmm0              # s = 0
    xorl %edx, %edx                         # k = 0
.Ltail_k_\@:
    # a = A[i][k]
    mov %rax, %rsi
    imul \common, %rsi
    add %rdx, %rsi
    shl $3, %rsi
    add \p1, %rsi
    vmovsd (%rsi), %xmm1

    # b = B[k][j]
    mov %rdx, %rdi
    imul \cols, %rdi
    add %rcx, %rdi
    shl $3, %rdi
    add \p2, %rdi
    vmovsd (%rdi), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0         # s += a * b

    inc %rdx
    cmp \common, %rdx
    jl .Ltail_k_\@

    # store s to out[i][j]
    mov %rax, %rsi
    imul \cols, %rsi
    add %rcx, %rsi
    shl $3, %rsi
    add \pout, %rsi
    vmovsd %xmm0, (%rsi)

    inc %rcx
    cmp \cols, %rcx
    jl .Ltail_j_\@

.Lnextrow_\@:
    inc %rax
    cmp \rows, %rax
    jl .Lrow_\@
.endm

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx     # ni
    movq %rsi, %rbp     # nj
    movq %rdx, %r12     # nk
    movq %rcx, %r13     # nl
    movq %r8,  %r14     # nm
    movq %r9,  %r15     # E

    # E = A * B
    movq 56(%rsp), %r8  # A
    movq 64(%rsp), %r9  # B
    # pout = %r15 (E)
    matmul %rbx, %r12, %rbp, %r8, %r9, %r15

    # F = C * D
    movq 80(%rsp), %r8  # C
    movq 88(%rsp), %r9  # D
    movq 72(%rsp), %r10 # F
    matmul %rbp, %r14, %r13, %r8, %r9, %r10

    # G = E * F
    # p1 = %r15 (E)
    movq 72(%rsp), %r9  # F
    movq 96(%rsp), %r10 # G
    matmul %rbx, %rbp, %r13, %r15, %r9, %r10

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
