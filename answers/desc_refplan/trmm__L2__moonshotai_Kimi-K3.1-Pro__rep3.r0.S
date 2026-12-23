.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12

    # ymm0 = [alpha, alpha, alpha, alpha]; xmm0 still contains alpha.
    vbroadcastsd %xmm0, %ymm0

    # r12 is the largest multiple of 4 not exceeding n.
    movq    %rsi, %r12
    andq    $-4, %r12

    xorl    %r9d, %r9d          # i = 0
    movq    %rcx, %r8           # r8 = &B[0][0]

.Louter_loop:
    cmpq    %rdi, %r9
    jge     .Ldone

    # The first contribution below the diagonal is A[i+1][i] * B[i+1].
    leaq    1(%r9), %r11        # k = i + 1
    cmpq    %rdi, %r11
    jge     .Lscale_begin       # No strictly lower entries for this column.

    # rax = &A[k][i] = A + 8 * (k*m + i).
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    leaq    (%rdx,%rax,8), %rax

    # r10 = &B[k][0], initially the row immediately below row i.
    leaq    (%r8,%rsi,8), %r10

.Lk_loop:
    # Keep B[i] as the running sum.  Its initial value supplies the
    # implicit unit-diagonal contribution.
    vbroadcastsd (%rax), %ymm2   # A[k][i]
    xorl    %ebx, %ebx           # j = 0

.Lacc_vector_test:
    cmpq    %r12, %rbx
    jge     .Lacc_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lacc_vector_test

.Lacc_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lacc_advance

    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lacc_scalar_test

.Lacc_advance:
    incq    %r11                # ++k
    cmpq    %rdi, %r11
    jge     .Lscale_begin

    leaq    (%rax,%rdi,8), %rax # &A[k+1][i]
    leaq    (%r10,%rsi,8), %r10 # &B[k+1][0]
    jmp     .Lk_loop

.Lscale_begin:
    # B[i] = alpha * accumulated B[i].
    xorl    %ebx, %ebx

.Lscale_vector_test:
    cmpq    %r12, %rbx
    jge     .Lscale_scalar_test

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vector_test

.Lscale_scalar_test:
    cmpq    %rsi, %rbx
    jge     .Lrow_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Lscale_scalar_test

.Lrow_done:
    incq    %r9
    leaq    (%r8,%rsi,8), %r8   # Advance to the next row of B.
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
