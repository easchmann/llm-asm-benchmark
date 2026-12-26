    .text
    .globl  lu
    .type   lu, @function
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %eax, %eax              # info = 0
    leaq    (,%rdi,8), %r9          # row stride in bytes
    xorl    %r8d, %r8d              # k = 0
    movq    %rsi, %r10              # rowk = &A[k*n]

    vpcmpeqd %xmm7, %xmm7, %xmm7
    vpsrlq  $1, %xmm7, %xmm7        # abs mask 0x7fff...

.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone

    # ---- pivot search ----
    movq    %r8, %r11               # p = k
    vmovsd  (%r10,%r8,8), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1     # best = |A[k,k]|
    leaq    1(%r8), %rcx            # i = k+1
    leaq    (%r10,%r9), %r12        # row i
.Lp:
    cmpq    %rdi, %rcx
    jge     .Lpd
    vmovsd  (%r12,%r8,8), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0
    vucomisd %xmm1, %xmm0
    jbe     .Lpn                    # not (xmm0 > xmm1), incl. unordered
    movq    %rcx, %r11
    vmovapd %xmm0, %xmm1
.Lpn:
    incq    %rcx
    addq    %r9, %r12
    jmp     .Lp
.Lpd:
    movq    %r11, (%rdx,%r8,8)      # ipiv[k] = p
    movq    %r11, %r13
    imulq   %r9, %r13
    addq    %rsi, %r13              # rowp
    vmovsd  (%r13,%r8,8), %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jne     .Lnz
    jp      .Lnz
    # pivot == 0
    testq   %rax, %rax
    jnz     .Lupd
    leaq    1(%r8), %rax
    jmp     .Lupd

.Lnz:
    cmpq    %r8, %r11
    je      .Ldiv
    # ---- swap rows k and p ----
    xorl    %ecx, %ecx
    movq    %rdi, %rbx
    andq    $-4, %rbx
.Lsv:
    cmpq    %rbx, %rcx
    jge     .Lss
    vmovupd (%r10,%rcx,8), %ymm0
    vmovupd (%r13,%rcx,8), %ymm1
    vmovupd %ymm1, (%r10,%rcx,8)
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Lsv
.Lss:
    cmpq    %rdi, %rcx
    jge     .Ldiv
    vmovsd  (%r10,%rcx,8), %xmm0
    vmovsd  (%r13,%rcx,8), %xmm1
    vmovsd  %xmm1, (%r10,%rcx,8)
    vmovsd  %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lss

.Ldiv:
    vmovsd  (%r10,%r8,8), %xmm3     # pivot
    leaq    1(%r8), %rcx
    leaq    (%r10,%r9), %r12
.Ldl:
    cmpq    %rdi, %rcx
    jge     .Lupd
    vmovsd  (%r12,%r8,8), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r8,8)
    incq    %rcx
    addq    %r9, %r12
    jmp     .Ldl

    # ---- trailing update ----
.Lupd:
    movq    %rdi, %rbx
    subq    %r8, %rbx
    decq    %rbx                    # m = n-k-1
    movq    %rbx, %rbp
    andq    $-4, %rbp               # vector part
    leaq    8(%r10,%r8,8), %r14     # &rowk[k+1]
    leaq    1(%r8), %rcx            # i = k+1
    leaq    (%r10,%r9), %r12        # row i
.Li:
    cmpq    %rdi, %rcx
    jge     .Lnext
    vbroadcastsd (%r12,%r8,8), %ymm4
    leaq    8(%r12,%r8,8), %r15     # &rowi[k+1]
    xorl    %r11d, %r11d            # j offset
.Lj:
    cmpq    %rbp, %r11
    jge     .Ljs
    vmulpd  (%r14,%r11,8), %ymm4, %ymm0
    vmovupd (%r15,%r11,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15,%r11,8)
    addq    $4, %r11
    jmp     .Lj
.Ljs:
    cmpq    %rbx, %r11
    jge     .Lin
    vmulsd  (%r14,%r11,8), %xmm4, %xmm0
    vmovsd  (%r15,%r11,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r11,8)
    incq    %r11
    jmp     .Ljs
.Lin:
    incq    %rcx
    addq    %r9, %r12
    jmp     .Li

.Lnext:
    incq    %r8
    addq    %r9, %r10
    jmp     .Lk

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
