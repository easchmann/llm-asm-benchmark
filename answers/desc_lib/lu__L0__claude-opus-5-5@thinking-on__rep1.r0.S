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
    pushq   %r15

    xorl    %eax, %eax              # info = 0
    leaq    (,%rdi,8), %r8          # row stride in bytes
    xorl    %ecx, %ecx              # k = 0
    movq    %rsi, %r9               # r9 = &A[k*n]

    vpcmpeqd %xmm15, %xmm15, %xmm15
    vpsrlq  $1, %xmm15, %xmm15      # abs mask 0x7fff...

.Lk_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # ---- pivot search ----
    movq    %rcx, %rbx              # p = k
    vmovsd  (%r9,%rcx,8), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1    # best = |A[k,k]|
    leaq    1(%rcx), %r10           # i = k+1
    leaq    (%r9,%r8), %r11         # &A[i*n]
.Lpiv_loop:
    cmpq    %rdi, %r10
    jge     .Lpiv_done
    vmovsd  (%r11,%rcx,8), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0
    vucomisd %xmm1, %xmm0
    jbe     .Lpiv_next              # not (xmm0 > xmm1), incl. unordered
    movq    %r10, %rbx
    vmovapd %xmm0, %xmm1
.Lpiv_next:
    incq    %r10
    addq    %r8, %r11
    jmp     .Lpiv_loop
.Lpiv_done:
    movq    %rbx, (%rdx,%rcx,8)     # ipiv[k] = p

    movq    %rbx, %r12
    imulq   %r8, %r12
    addq    %rsi, %r12              # r12 = &A[p*n]
    vmovsd  (%r12,%rcx,8), %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2
    jp      .Lnonzero
    jne     .Lnonzero

    # zero pivot
    testq   %rax, %rax
    jnz     .Lupdate
    leaq    1(%rcx), %rax
    jmp     .Lupdate

.Lnonzero:
    cmpq    %rcx, %rbx
    je      .Ldiv

    # ---- swap rows k and p ----
    xorl    %r10d, %r10d
    movq    %rdi, %r13
    andq    $-4, %r13
.Lsw4:
    cmpq    %r13, %r10
    jge     .Lsw1
    vmovupd (%r9,%r10,8), %ymm0
    vmovupd (%r12,%r10,8), %ymm1
    vmovupd %ymm1, (%r9,%r10,8)
    vmovupd %ymm0, (%r12,%r10,8)
    addq    $4, %r10
    jmp     .Lsw4
.Lsw1:
    cmpq    %rdi, %r10
    jge     .Ldiv
    vmovsd  (%r9,%r10,8), %xmm0
    vmovsd  (%r12,%r10,8), %xmm1
    vmovsd  %xmm1, (%r9,%r10,8)
    vmovsd  %xmm0, (%r12,%r10,8)
    incq    %r10
    jmp     .Lsw1

.Ldiv:
    vmovsd  (%r9,%rcx,8), %xmm3     # pivot A[k,k]
    leaq    1(%rcx), %r10
    leaq    (%r9,%r8), %r11
.Ldiv_loop:
    cmpq    %rdi, %r10
    jge     .Lupdate
    vmovsd  (%r11,%rcx,8), %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %r10
    addq    %r8, %r11
    jmp     .Ldiv_loop

    # ---- trailing update ----
.Lupdate:
    leaq    1(%rcx), %r10           # i = k+1
    leaq    (%r9,%r8), %r11         # &A[i*n]
    movq    %rdi, %r13
    subq    %rcx, %r13
    decq    %r13                    # m = n-k-1
    movq    %r13, %r14
    andq    $-4, %r14               # m & ~3
    leaq    8(%r9,%rcx,8), %r15     # &A[k*n + k+1]
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Lk_next
    vbroadcastsd (%r11,%rcx,8), %ymm0   # a = A[i,k]
    leaq    8(%r11,%rcx,8), %r12    # &A[i*n + k+1]
    xorl    %ebx, %ebx
.Lj4:
    cmpq    %r14, %rbx
    jge     .Lj1
    vmovupd (%r15,%rbx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r12,%rbx,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rbx,8)
    addq    $4, %rbx
    jmp     .Lj4
.Lj1:
    cmpq    %r13, %rbx
    jge     .Li_next
    vmovsd  (%r15,%rbx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r12,%rbx,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rbx,8)
    incq    %rbx
    jmp     .Lj1
.Li_next:
    incq    %r10
    addq    %r8, %r11
    jmp     .Li_loop

.Lk_next:
    incq    %rcx
    addq    %r8, %r9
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
