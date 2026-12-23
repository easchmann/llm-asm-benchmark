    .text
    .globl cholesky
    .type cholesky, @function

# dot product of P[0..LEN-1] and Q[0..LEN-1] -> xmm0
# clobbers rcx, rdx, ymm4, ymm5
.macro DOT P, Q, LEN
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %ecx, %ecx
    movq    \LEN, %rdx
    andq    $-4, %rdx
1:
    cmpq    %rdx, %rcx
    jge     2f
    vmovupd (\P,%rcx,8), %ymm5
    vmulpd  (\Q,%rcx,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     1b
2:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
3:
    cmpq    \LEN, %rcx
    jge     4f
    vmovsd  (\P,%rcx,8), %xmm5
    vmulsd  (\Q,%rcx,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rcx
    jmp     3b
4:
    vmovapd %xmm4, %xmm0
.endm

cholesky:
    pushq   %r12
    leaq    (,%rdi,8), %r10        # row stride in bytes
    xorq    %r8, %r8               # j = 0
    movq    %rsi, %r11             # r11 = &A[j][0]
.Lcol:
    DOT     %r11, %r11, %r8
    vmovsd  (%r11,%r8,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1    # d = A[j][j] - sum
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jbe     .Lfail                 # d <= 0 or NaN
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%r8,8)

    leaq    1(%r8), %r9            # i = j+1
    leaq    (%r11,%r10), %r12      # r12 = &A[i][0]
.Lrow:
    cmpq    %rdi, %r9
    jge     .Lnextcol
    DOT     %r12, %r11, %r8
    vmovsd  (%r12,%r8,8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%r8,8)
    incq    %r9
    addq    %r10, %r12
    jmp     .Lrow

.Lnextcol:
    incq    %r8
    addq    %r10, %r11
    cmpq    %rdi, %r8
    jl      .Lcol

    xorl    %eax, %eax
    vzeroupper
    popq    %r12
    ret

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    popq    %r12
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
