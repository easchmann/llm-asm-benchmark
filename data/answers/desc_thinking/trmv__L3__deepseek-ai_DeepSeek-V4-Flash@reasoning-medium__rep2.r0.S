    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl    %r8d, %r8d              # i = 0

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Ldone                  # if (i >= n) done

    movq    %r8, %rax
    imulq   %rdi, %rax              # i * n
    shlq    $3, %rax                # byte offset of row i
    leaq    (%rsi,%rax), %r10       # row pointer

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator for vectorized part
    xorl    %r9d, %r9d              # j = 0
    movq    %r8, %r11               # row length limit = i

    cmpq    $3, %r11
    jl      .Ltail                  # fewer than 4 elements, scalar only

.Lvec_loop:
    leaq    3(%r9), %rax
    cmpq    %r11, %rax
    jg      .Lvector_done           # if (j + 3 > i) stop vector loop

    vmovupd (%r10,%r9,8), %ymm1     # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2     # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r9
    jmp     .Lvec_loop

.Lvector_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail:
    cmpq    %r11, %r9
    jg      .Lwrite

    vmovsd  (%r10,%r9,8), %xmm1
    vmovsd  (%rdx,%r9,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r9
    jmp     .Ltail

.Lwrite:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
