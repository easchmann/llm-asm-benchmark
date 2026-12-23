    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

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
    shlq    $3, %r9                 # r9 = row stride in bytes
    xorl    %r8d, %r8d              # k = 0
    movq    %rsi, %r10              # r10 = &A[k*n]
    vmovapd .Labsmask(%rip), %xmm15

.Lk_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # ---- pivot search ----
    movq    %r8, %rbx               # p = k
    vmovsd  (%r10,%r8,8), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1    # max = |A[k][k]|
    leaq    1(%r8), %r11            # i = k+1
    leaq    (%r10,%r9), %rcx
    leaq    (%rcx,%r8,8), %rcx      # rcx = &A[(k+1)*n + k]
.Lps_loop:
    cmpq    %rdi, %r11
    jge     .Lps_done
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0
    vucomisd %xmm1, %xmm0
    jbe     .Lps_next
    movq    %r11, %rbx
    vmovapd %xmm0, %xmm1
.Lps_next:
    incq    %r11
    addq    %r9, %rcx
    jmp     .Lps_loop
.Lps_done:
    movq    %rbx, (%rdx,%r8,8)      # ipiv[k] = p

    movq    %rbx, %r12
    imulq   %r9, %r12
    addq    %rsi, %r12              # r12 = &A[p*n]

    vmovsd  (%r12,%r8,8), %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jne     .Lnonzero
    jp      .Lnonzero
    # zero pivot
    testq   %rax, %rax
    jnz     .Lupdate
    leaq    1(%r8), %rax
    jmp     .Lupdate

.Lnonzero:
    cmpq    %r8, %rbx
    je      .Ldiv
    # swap rows k and p
    xorl    %r11d, %r11d
.Lswap_loop:
    cmpq    %rdi, %r11
    jge     .Ldiv
    vmovsd  (%r10,%r11,8), %xmm0
    vmovsd  (%r12,%r11,8), %xmm1
    vmovsd  %xmm1, (%r10,%r11,8)
    vmovsd  %xmm0, (%r12,%r11,8)
    incq    %r11
    jmp     .Lswap_loop

.Ldiv:
    vmovsd  (%r10,%r8,8), %xmm2     # pivot A[k][k]
    leaq    1(%r8), %r11
    leaq    (%r10,%r9), %rcx
    leaq    (%rcx,%r8,8), %rcx
.Ldiv_loop:
    cmpq    %rdi, %r11
    jge     .Lupdate
    vmovsd  (%rcx), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    incq    %r11
    addq    %r9, %rcx
    jmp     .Ldiv_loop

    # ---- trailing update ----
.Lupdate:
    leaq    1(%r8), %r11            # i = k+1
    leaq    (%r10,%r9), %r13        # r13 = &A[i*n]
.Lui_loop:
    cmpq    %rdi, %r11
    jge     .Lk_next
    vbroadcastsd (%r13,%r8,8), %ymm0   # l = A[i][k]
    leaq    1(%r8), %r14            # j = k+1
.Luj_vec:
    leaq    4(%r14), %rcx
    cmpq    %rdi, %rcx
    jg      .Luj_tail
    vmovupd (%r10,%r14,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%r14,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r14,8)
    movq    %rcx, %r14
    jmp     .Luj_vec
.Luj_tail:
    cmpq    %rdi, %r14
    jge     .Lui_next
    vmovsd  (%r10,%r14,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%r14,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r14,8)
    incq    %r14
    jmp     .Luj_tail
.Lui_next:
    incq    %r11
    addq    %r9, %r13
    jmp     .Lui_loop

.Lk_next:
    incq    %r8
    addq    %r9, %r10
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
