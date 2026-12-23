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
    movq    %rdi, %r9
    shlq    $3, %r9                 # row stride in bytes
    movabsq $0x7fffffffffffffff, %rcx
    vmovq   %rcx, %xmm15            # abs mask
    xorq    %r8, %r8                # k = 0

.Lk_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # r13 = &A[k][0], r10 = &A[k][k]
    movq    %r8, %r13
    imulq   %r9, %r13
    addq    %rsi, %r13
    leaq    (%r13,%r8,8), %r10

    # ---- pivot search ----
    vmovsd  (%r10), %xmm0
    vandpd  %xmm15, %xmm0, %xmm1    # max abs
    movq    %r8, %r11               # p = k
    leaq    1(%r8), %rcx            # i = k+1
    leaq    (%r10,%r9), %rbx        # &A[i][k]
.Lps_loop:
    cmpq    %rdi, %rcx
    jge     .Lps_end
    vmovsd  (%rbx), %xmm2
    vandpd  %xmm15, %xmm2, %xmm2
    vucomisd %xmm1, %xmm2           # xmm2 > xmm1 ?
    jbe     .Lps_next
    vmovapd %xmm2, %xmm1
    movq    %rcx, %r11
.Lps_next:
    incq    %rcx
    addq    %r9, %rbx
    jmp     .Lps_loop
.Lps_end:
    movq    %r11, (%rdx,%r8,8)      # ipiv[k] = p

    # r12 = &A[p][0]
    movq    %r11, %r12
    imulq   %r9, %r12
    addq    %rsi, %r12
    vmovsd  (%r12,%r8,8), %xmm0     # A[p][k]
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm0
    jp      .Lnonzero
    je      .Lzero

.Lnonzero:
    cmpq    %r8, %r11
    je      .Lswap_done
    # swap rows k (r13) and p (r12)
    xorq    %rcx, %rcx
.Lsw4:
    leaq    4(%rcx), %rbx
    cmpq    %rdi, %rbx
    jg      .Lsw1
    vmovupd (%r13,%rcx,8), %ymm1
    vmovupd (%r12,%rcx,8), %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)
    vmovupd %ymm1, (%r12,%rcx,8)
    movq    %rbx, %rcx
    jmp     .Lsw4
.Lsw1:
    cmpq    %rdi, %rcx
    jge     .Lswap_done
    vmovsd  (%r13,%rcx,8), %xmm1
    vmovsd  (%r12,%rcx,8), %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)
    vmovsd  %xmm1, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lsw1
.Lswap_done:
    vmovsd  (%r10), %xmm0           # pivot A[k][k]
    leaq    1(%r8), %rcx
    leaq    (%r10,%r9), %rbx
.Ldiv_loop:
    cmpq    %rdi, %rcx
    jge     .Lupdate
    vmovsd  (%rbx), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx)
    incq    %rcx
    addq    %r9, %rbx
    jmp     .Ldiv_loop

.Lzero:
    testq   %rax, %rax
    jnz     .Lupdate
    leaq    1(%r8), %rax

.Lupdate:
    # for i = k+1..n-1
    leaq    1(%r8), %r15            # i
    leaq    (%r13,%r9), %r14        # &A[i][0]
.Li_loop:
    cmpq    %rdi, %r15
    jge     .Lk_next
    vbroadcastsd (%r14,%r8,8), %ymm1   # A[i][k]
    leaq    1(%r8), %rcx            # j = k+1
.Lj4:
    leaq    4(%rcx), %rbx
    cmpq    %rdi, %rbx
    jg      .Lj1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r14,%rcx,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rcx,8)
    movq    %rbx, %rcx
    jmp     .Lj4
.Lj1:
    cmpq    %rdi, %rcx
    jge     .Li_next
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r14,%rcx,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Lj1
.Li_next:
    incq    %r15
    addq    %r9, %r14
    jmp     .Li_loop

.Lk_next:
    incq    %r8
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
