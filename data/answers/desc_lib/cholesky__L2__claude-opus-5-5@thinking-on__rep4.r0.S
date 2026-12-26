    .text
    .globl cholesky
    .type cholesky, @function
# long cholesky(long n, double *A)
#   rdi = n, rsi = A
cholesky:
    movq    %rdi, %r10              # r10 = n
    leaq    (,%rdi,8), %rcx         # rcx = row stride in bytes
    xorq    %r8, %r8                # r8 = j
    movq    %rsi, %r9               # r9 = &A[j][0]

.Lj_loop:
    cmpq    %r10, %r8
    jge     .Ldone

    # ---- d = A[j][j] - sum_{k<j} L[j][k]^2 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lv1:
    leaq    4(%rax), %rdi
    cmpq    %r8, %rdi
    jg      .Lv1_end
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rdi, %rax
    jmp     .Lv1
.Lv1_end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ls1:
    cmpq    %r8, %rax
    jge     .Ls1_end
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ls1
.Ls1_end:
    vmovsd  (%r9,%r8,8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2     # d
    vxorpd  %xmm3, %xmm3, %xmm3
    vcomisd %xmm3, %xmm2            # compare d with 0
    jbe     .Lfail                  # d <= 0 or NaN
    vsqrtsd %xmm2, %xmm2, %xmm2     # s = sqrt(d)
    vmovsd  %xmm2, (%r9,%r8,8)

    # ---- column below diagonal ----
    leaq    1(%r8), %r11            # i = j+1
    leaq    (%r9,%rcx), %rdx        # rdx = &A[i][0]
.Li_loop:
    cmpq    %r10, %r11
    jge     .Li_end

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lv2:
    leaq    4(%rax), %rdi
    cmpq    %r8, %rdi
    jg      .Lv2_end
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%r9,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rdi, %rax
    jmp     .Lv2
.Lv2_end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ls2:
    cmpq    %r8, %rax
    jge     .Ls2_end
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ls2
.Ls2_end:
    vmovsd  (%rdx,%r8,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vdivsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r8,8)

    incq    %r11
    addq    %rcx, %rdx
    jmp     .Li_loop
.Li_end:
    incq    %r8
    addq    %rcx, %r9
    jmp     .Lj_loop

.Ldone:
    xorl    %eax, %eax
    vzeroupper
    ret

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
