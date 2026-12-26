    .text
    .globl lu
    .type lu, @function
# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    xorl    %eax, %eax              # info = 0
    leaq    (,%rdi,8), %r9          # row stride in bytes
    vpcmpeqd %ymm15, %ymm15, %ymm15
    vpsrlq  $1, %ymm15, %ymm15      # abs mask 0x7fff...
    xorl    %ecx, %ecx              # k = 0
    movq    %rsi, %r8               # r8 = &A[k*n]

.Lk:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # ---- pivot search in column k ----
    leaq    (%r8,%rcx,8), %r10      # &A[k][k]
    vmovsd  (%r10), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    # maxv = |A_kk|
    movq    %rcx, %r11              # p = k
    leaq    1(%rcx), %rbx           # i = k+1
    movq    %r10, %r12
    addq    %r9, %r12               # &A[i][k]
.Ls:
    cmpq    %rdi, %rbx
    jge     .Lsd
    vmovsd  (%r12), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe     .Lsn                    # not strictly greater (or unordered)
    vmovapd %xmm1, %xmm0
    movq    %rbx, %r11
.Lsn:
    incq    %rbx
    addq    %r9, %r12
    jmp     .Ls
.Lsd:
    movq    %r11, (%rdx,%rcx,8)     # ipiv[k] = p

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnz
    jne     .Lnz
    # zero pivot
    testq   %rax, %rax
    jnz     .Lnext
    leaq    1(%rcx), %rax
    jmp     .Lnext

.Lnz:
    cmpq    %rcx, %r11
    je      .Lnoswap
    # ---- swap rows k and p ----
    movq    %r11, %r12
    imulq   %r9, %r12
    addq    %rsi, %r12              # &A[p*n]
    xorl    %r13d, %r13d            # j = 0
.Lsw4:
    leaq    4(%r13), %r14
    cmpq    %rdi, %r14
    jg      .Lsw1
    vmovupd (%r8,%r13,8), %ymm1
    vmovupd (%r12,%r13,8), %ymm2
    vmovupd %ymm2, (%r8,%r13,8)
    vmovupd %ymm1, (%r12,%r13,8)
    movq    %r14, %r13
    jmp     .Lsw4
.Lsw1:
    cmpq    %rdi, %r13
    jge     .Lnoswap
    vmovsd  (%r8,%r13,8), %xmm1
    vmovsd  (%r12,%r13,8), %xmm2
    vmovsd  %xmm2, (%r8,%r13,8)
    vmovsd  %xmm1, (%r12,%r13,8)
    incq    %r13
    jmp     .Lsw1

.Lnoswap:
    vmovsd  (%r10), %xmm3           # pivot
    leaq    1(%rcx), %rbx           # i = k+1
    movq    %r8, %r12               # row pointer
.Li:
    cmpq    %rdi, %rbx
    jge     .Lnext
    addq    %r9, %r12               # &A[i*n]
    vmovsd  (%r12,%rcx,8), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm4     # l = A_ik / piv
    vmovsd  %xmm4, (%r12,%rcx,8)
    vbroadcastsd %xmm4, %ymm4
    leaq    1(%rcx), %r13           # j = k+1
.Lj4:
    leaq    4(%r13), %r14
    cmpq    %rdi, %r14
    jg      .Lj1
    vmovupd (%r8,%r13,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r12,%r13,8), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r12,%r13,8)
    movq    %r14, %r13
    jmp     .Lj4
.Lj1:
    cmpq    %rdi, %r13
    jge     .Ljd
    vmovsd  (%r8,%r13,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%r12,%r13,8), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12,%r13,8)
    incq    %r13
    jmp     .Lj1
.Ljd:
    incq    %rbx
    jmp     .Li

.Lnext:
    incq    %rcx
    addq    %r9, %r8
    jmp     .Lk

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
