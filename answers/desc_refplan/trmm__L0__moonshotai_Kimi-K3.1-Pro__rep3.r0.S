.text
.globl trmm
.type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    # ymm0 = alpha in all four lanes; xmm0 retains alpha in its low lane.
    vbroadcastsd %xmm0, %ymm0

    # r12 = largest multiple of 4 not exceeding n.
    movq    %rsi, %r12
    andq    $-4, %r12

    xorl    %r9d, %r9d          # i = 0
    movq    %rcx, %r8           # r8 = &B[i][0]

.Louter_row:
    # k = i + 1.  If k == m, this row only needs scaling.
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .Lscale_row

    # rax = &A[k][i] = A + (k*m + i).
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[k][0], initially the row immediately below row i.
    leaq    (%r8,%rsi,8), %r10

.Lk_row:
    vbroadcastsd (%rax), %ymm2   # A[k][i]
    xorl    %ebx, %ebx           # j = 0

.Lk_vector:
    cmpq    %r12, %rbx
    jge     .Lk_scalar

    vmovupd (%r8,%rbx,8), %ymm4
    vmovupd (%r10,%rbx,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lk_vector

.Lk_scalar:
    cmpq    %rsi, %rbx
    jge     .Lnext_k

    vmovsd  (%r8,%rbx,8), %xmm4
    vmovsd  (%r10,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lk_scalar

.Lnext_k:
    incq    %r11
    leaq    (%rax,%rdi,8), %rax  # Next A row, same column i.
    leaq    (%r10,%rsi,8), %r10  # Next B row.
    cmpq    %rdi, %r11
    jl      .Lk_row

.Lscale_row:
    xorl    %ebx, %ebx           # j = 0

.Lscale_vector:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector

.Lscale_scalar:
    cmpq    %rsi, %rbx
    jge     .Lrow_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar

.Lrow_done:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8
    cmpq    %rdi, %r9
    jl      .Louter_row

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
