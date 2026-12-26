    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha, all lanes

    movq    %r12, %rdi
    salq    $3, %rdi            # A row stride in bytes = m*8
    movq    %r13, %rsi
    salq    $3, %rsi            # B row stride in bytes = n*8

    xorl    %ebx, %ebx          # i = 0

.Louter:
    cmpq    %r12, %rbx
    jae     .Ldone

    # r8 = &B[i][0]
    movq    %r15, %r8
    movq    %rbx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %rax, %r8

    xorl    %ebp, %ebp          # base column index = 0

.Lchunk:
    # remaining = n - base
    movq    %r13, %rax
    subq    %rbp, %rax
    cmpq    $4, %rax
    jl      .Lscalar_tail

    # --- process 4 columns with one YMM register ---

    # rdx = &B[i][base]
    movq    %r8, %rdx
    movq    %rbp, %rax
    salq    $3, %rax
    addq    %rax, %rdx

    # acc = alpha * B[i][base..base+3]
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3

    # pA = A + ((i+1)*m + i)
    movq    %r14, %r9
    movq    %rbx, %rax
    incq    %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    salq    $3, %rax
    addq    %rax, %r9

    # r10 = B + ((i+1)*n + base)
    movq    %rbx, %rax
    incq    %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    salq    $3, %rax
    addq    %r15, %rax
    movq    %rax, %r10

    movq    %rbx, %r11
    incq    %r11                # k = i + 1

.Lvec_k:
    cmpq    %r12, %r11
    jge     .Lvec_k_done

    # coeff = alpha * A[k*m + i]
    vmovsd  (%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1

    # acc += coeff * B[k][base..base+3]
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

    incq    %r11
    addq    %rdi, %r9           # next A row, same column
    addq    %rsi, %r10          # next B row, same column
    jmp     .Lvec_k

.Lvec_k_done:
    vmovupd %ymm3, (%rdx)

    addq    $4, %rbp
    jmp     .Lchunk

    # --- scalar tail for remaining columns ---
.Lscalar_tail:
    cmpq    %r13, %rbp
    jae     .Lnext_i

    # rdx = &B[i][base]
    movq    %r8, %rdx
    movq    %rbp, %rax
    salq    $3, %rax
    addq    %rax, %rdx

    # sum = alpha * B[i][base]
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3

    # pA = A + ((i+1)*m + i)
    movq    %r14, %r9
    movq    %rbx, %rax
    incq    %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    salq    $3, %rax
    addq    %rax, %r9

    # r10 = B + ((i+1)*n + base)
    movq    %rbx, %rax
    incq    %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    salq    $3, %rax
    addq    %r15, %rax
    movq    %rax, %r10

    movq    %rbx, %r11
    incq    %r11                # k = i + 1

.Lscalar_k:
    cmpq    %r12, %r11
    jge     .Lscalar_col_done

    # coeff = alpha * A[k*m + i]
    vmovsd  (%r9), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1

    # sum += coeff * B[k][base]
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3

    incq    %r11
    addq    %rdi, %r9
    addq    %rsi, %r10
    jmp     .Lscalar_k

.Lscalar_col_done:
    vmovsd  %xmm3, (%rdx)

    incq    %rbp
    jmp     .Lscalar_tail

.Lnext_i:
    incq    %rbx
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
