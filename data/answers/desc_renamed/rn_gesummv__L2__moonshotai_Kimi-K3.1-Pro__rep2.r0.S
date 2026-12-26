.text
.globl combo_matvec
.type combo_matvec, @function

combo_matvec:
    # System V arguments:
    #   rdi = out, rsi = Q, xmm0 = b2, rdx = n
    #   rcx = work (unused), r8 = P, xmm1 = a1, r9 = xv
    #
    # Accumulate directly into out.  P and Q are traversed one column at
    # a time, so all matrix accesses are contiguous.

    # r11 = n rounded down to a multiple of four.
    movq    %rdx, %r11
    andq    $-4, %r11

    # Initialize out to zero.
    vxorpd  %ymm7, %ymm7, %ymm7
    xorl    %eax, %eax

.Lzero_vector:
    cmpq    %r11, %rax
    jae     .Lzero_tail
    vmovupd %ymm7, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vector

.Lzero_tail:
    cmpq    %rdx, %rax
    jae     .Lcolumns_begin
    vmovsd  %xmm7, (%rdi,%rax,8)
    incq    %rax
    jmp     .Lzero_tail

.Lcolumns_begin:
    xorl    %r10d, %r10d             # r10 = column j

.Lcolumn_loop:
    # Form the two coefficients for this column:
    # xmm3 = a1 * xv[j], xmm4 = b2 * xv[j].
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vmulsd  %xmm0, %xmm2, %xmm4
    vbroadcastsd %xmm3, %ymm3
    vbroadcastsd %xmm4, %ymm4

    xorl    %eax, %eax               # rax = row i

.Lrow_vector:
    cmpq    %r11, %rax
    jae     .Lrow_tail

    vmovupd (%rdi,%rax,8), %ymm7
    vmovupd (%r8,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%rsi,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lrow_tail:
    cmpq    %rdx, %rax
    jae     .Lnext_column

    vmovsd  (%rdi,%rax,8), %xmm7
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%rsi,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi,%rax,8)

    incq    %rax
    jmp     .Lrow_tail

.Lnext_column:
    # Advance both matrix pointers by one column (n doubles).
    leaq    (%r8,%rdx,8), %r8
    leaq    (%rsi,%rdx,8), %rsi
    incq    %r10
    cmpq    %rdx, %r10
    jb      .Lcolumn_loop

    vzeroupper
    ret

.size combo_matvec, .-combo_matvec
.section .note.GNU-stack,"",@progbits
