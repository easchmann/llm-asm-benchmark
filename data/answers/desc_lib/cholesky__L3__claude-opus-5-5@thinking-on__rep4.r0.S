    .text
    .globl  cholesky
    .type   cholesky, @function
# long cholesky(long n, double *A)
#   rdi = n, rsi = A
cholesky:
    xorq    %r8, %r8                # j = 0
    movq    %rsi, %r9               # r9 = &A[j*n]
    leaq    0(,%rdi,8), %rcx        # row stride in bytes

.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %r10               # i = j
    movq    %r9, %r11               # r11 = &A[i*n]

.Li_loop:
    cmpq    %rdi, %r10
    jge     .Lnext_j

    # s = dot(row i[0..j), row j[0..j))
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              # k = 0
    movq    %r8, %rdx
    andq    $-4, %rdx               # j rounded down to multiple of 4
.Lvec:
    cmpq    %rdx, %rax
    jge     .Lvec_end
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%r9,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec
.Lvec_end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lscal:
    cmpq    %r8, %rax
    jge     .Lscal_end
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscal
.Lscal_end:
    vmovsd  (%r11,%r8,8), %xmm2     # A[i][j]
    vsubsd  %xmm0, %xmm2, %xmm2     # xmm2 = A[i][j] - s

    cmpq    %r8, %r10
    jne     .Loffdiag

    # diagonal element
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2
    jbe     .Lfail                  # d <= 0 or NaN
    vsqrtsd %xmm2, %xmm2, %xmm7     # xmm7 = L[j][j]
    vmovsd  %xmm7, (%r11,%r8,8)
    jmp     .Lnext_i

.Loffdiag:
    vdivsd  %xmm7, %xmm2, %xmm2     # (A[i][j]-s)/L[j][j]
    vmovsd  %xmm2, (%r11,%r8,8)

.Lnext_i:
    incq    %r10
    addq    %rcx, %r11
    jmp     .Li_loop

.Lnext_j:
    incq    %r8
    addq    %rcx, %r9
    jmp     .Lj_loop

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    ret

.Ldone:
    xorl    %eax, %eax
    vzeroupper
    ret
    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
