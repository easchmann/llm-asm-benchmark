    .text
    .globl  lu
    .type   lu, @function
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %eax, %eax              # info = 0
    movq    %rdi, %r9
    shlq    $3, %r9                 # row stride in bytes
    xorl    %r8d, %r8d              # k = 0
    movq    %rsi, %r11              # r11 = &A[k][0]
    movabsq $0x7fffffffffffffff, %rcx
    vmovq   %rcx, %xmm15            # abs mask

.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone

    # ---- pivot search in column k ----
    vmovsd  (%r11,%r8,8), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    # maxv = |A[k][k]|
    movq    %r8, %r12               # p = k
    leaq    1(%r8), %rcx            # i = k+1
    leaq    (%r11,%r9), %r13        # &A[i][0]
.Lps:
    cmpq    %rdi, %rcx
    jge     .Lpsd
    vmovsd  (%r13,%r8,8), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe     .Lpsn                   # skip if v <= maxv or unordered
    vmovapd %xmm1, %xmm0
    movq    %rcx, %r12
.Lpsn:
    incq    %rcx
    addq    %r9, %r13
    jmp     .Lps
.Lpsd:
    movq    %r12, (%rdx,%r8,8)      # ipiv[k] = p

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnz
    jne     .Lnz
    # zero pivot
    testq   %rax, %rax
    jnz     .Lnext
    leaq    1(%r8), %rax
    jmp     .Lnext

.Lnz:
    cmpq    %r8, %r12
    je      .Lnoswap
    # ---- swap rows k and p ----
    movq    %r12, %r13
    imulq   %r9, %r13
    addq    %rsi, %r13              # &A[p][0]
    xorl    %ecx, %ecx
    movq    %rdi, %r14
    andq    $-4, %r14
.Lsw4:
    cmpq    %r14, %rcx
    jge     .Lsw1
    vmovupd (%r11,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)
    vmovupd %ymm1, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Lsw4
.Lsw1:
    cmpq    %rdi, %rcx
    jge     .Lnoswap
    vmovsd  (%r11,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmovsd  %xmm2, (%r11,%rcx,8)
    vmovsd  %xmm1, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lsw1

.Lnoswap:
    vmovsd  (%r11,%r8,8), %xmm3     # pivot
    leaq    1(%r8), %r14            # jstart = k+1
    movq    %rdi, %r15
    subq    %r14, %r15              # len = n-k-1
    andq    $-4, %r15
    addq    %r14, %r15              # vector end
    movq    %r14, %rcx              # i = k+1
    leaq    (%r11,%r9), %r13        # &A[i][0]
.Li:
    cmpq    %rdi, %rcx
    jge     .Lnext
    vmovsd  (%r13,%r8,8), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm4     # l = A[i][k] / pivot
    vmovsd  %xmm4, (%r13,%r8,8)
    vbroadcastsd %xmm4, %ymm4
    movq    %r14, %rbx              # j = k+1
.Lj4:
    cmpq    %r15, %rbx
    jge     .Lj1
    vmovupd (%r11,%rbx,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%r13,%rbx,8), %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rbx,8)
    addq    $4, %rbx
    jmp     .Lj4
.Lj1:
    cmpq    %rdi, %rbx
    jge     .Ljd
    vmovsd  (%r11,%rbx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%r13,%rbx,8), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rbx,8)
    incq    %rbx
    jmp     .Lj1
.Ljd:
    incq    %rcx
    addq    %r9, %r13
    jmp     .Li

.Lnext:
    incq    %r8
    addq    %r9, %r11
    jmp     .Lk

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
