    .text
    .globl  cholesky
    .type   cholesky, @function
# long cholesky(long n, double *A)
#   rdi = n, rsi = A
cholesky:
    leaq    0(,%rdi,8), %rdx        # row stride in bytes
    xorl    %r8d, %r8d              # j = 0
    movq    %rsi, %r9               # r9 = &A[j][0]

.Lj_loop:
    cmpq    %rdi, %r8
    jae     .Lsuccess

    movq    %r8, %r10               # i = j
    movq    %r9, %r11               # r11 = &A[i][0]

.Li_loop:
    cmpq    %rdi, %r10
    jae     .Lnext_j

    # ---- dot = sum_{k<j} A[i][k]*A[j][k] -> xmm0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx              # k = 0
.Lvec4:
    leaq    4(%rcx), %rax
    cmpq    %r8, %rax
    ja      .Lreduce
    vmovupd (%r11,%rcx,8), %ymm1
    vmulpd  (%r9,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rax, %rcx
    jmp     .Lvec4
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Lscalar:
    cmpq    %r8, %rcx
    jae     .Ldot_done
    vmovsd  (%r11,%rcx,8), %xmm1
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lscalar
.Ldot_done:

    # s = A[i][j] - dot
    vmovsd  (%r11,%r8,8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2

    cmpq    %r8, %r10
    jne     .Loffdiag

    # diagonal: need s > 0 (fails also for NaN)
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2
    jbe     .Lfail
    vsqrtsd %xmm2, %xmm2, %xmm4     # xmm4 = L[j][j]
    vmovsd  %xmm4, (%r11,%r8,8)
    jmp     .Lnext_i

.Loffdiag:
    vdivsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r8,8)

.Lnext_i:
    incq    %r10
    addq    %rdx, %r11
    jmp     .Li_loop

.Lnext_j:
    incq    %r8
    addq    %rdx, %r9
    jmp     .Lj_loop

.Lsuccess:
    xorl    %eax, %eax
    vzeroupper
    ret

.Lfail:
    leaq    1(%r8), %rax
    vzeroupper
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
