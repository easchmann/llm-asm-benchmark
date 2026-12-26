    .text
    .globl  lu
    .type   lu, @function
# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    xorl    %eax, %eax              # info = 0
    movq    %rdi, %r9
    shlq    $3, %r9                 # row stride in bytes
    xorq    %r8, %r8                # k = 0
    movq    %rsi, %r10              # r10 = &A[k*n]
    vmovapd .Labsmask(%rip), %xmm7  # abs mask

.Lk_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    # ---- pivot search in column k ----
    leaq    (%r10,%r8,8), %r11      # &A[k*n+k]
    vmovsd  (%r11), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1     # max = |A[k][k]|
    movq    %r8, %rbx               # p = k
    leaq    1(%r8), %rcx            # i = k+1
    movq    %r11, %r12
.Lsearch:
    cmpq    %rdi, %rcx
    jge     .Lsearch_done
    addq    %r9, %r12
    vmovsd  (%r12), %xmm2
    vandpd  %xmm7, %xmm2, %xmm2
    vucomisd %xmm1, %xmm2           # compare |a| with max
    jbe     .Lsearch_next           # not strictly greater (or unordered)
    vmovapd %xmm2, %xmm1
    movq    %rcx, %rbx
.Lsearch_next:
    incq    %rcx
    jmp     .Lsearch
.Lsearch_done:
    movq    %rbx, (%rdx,%r8,8)      # ipiv[k] = p

    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm1
    jp      .Lnonzero
    jne     .Lnonzero
    # zero pivot column
    testq   %rax, %rax
    jnz     .Lnext_k
    leaq    1(%r8), %rax
    jmp     .Lnext_k

.Lnonzero:
    cmpq    %r8, %rbx
    je      .Lnoswap
    # swap rows k and p over the full length
    movq    %rbx, %r12
    imulq   %r9, %r12
    addq    %rsi, %r12              # &A[p*n]
    xorq    %rcx, %rcx
.Lswap:
    cmpq    %rdi, %rcx
    jge     .Lnoswap
    vmovsd  (%r10,%rcx,8), %xmm4
    vmovsd  (%r12,%rcx,8), %xmm5
    vmovsd  %xmm5, (%r10,%rcx,8)
    vmovsd  %xmm4, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lswap

.Lnoswap:
    vmovsd  (%r11), %xmm0           # pivot = A[k][k]
    leaq    1(%r8), %rcx            # i = k+1
    movq    %r10, %r12              # row i pointer
.Li_loop:
    cmpq    %rdi, %rcx
    jge     .Lnext_k
    addq    %r9, %r12               # &A[i*n]
    vmovsd  (%r12,%r8,8), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1     # l = A[i][k] / pivot
    vmovsd  %xmm1, (%r12,%r8,8)
    vbroadcastsd %xmm1, %ymm6

    leaq    1(%r8), %r13            # j = k+1
.Lj_vec:
    leaq    4(%r13), %rbx
    cmpq    %rdi, %rbx
    jg      .Lj_scalar
    vmovupd (%r10,%r13,8), %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vmovupd (%r12,%r13,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%r13,8)
    movq    %rbx, %r13
    jmp     .Lj_vec
.Lj_scalar:
    cmpq    %rdi, %r13
    jge     .Li_next
    vmovsd  (%r10,%r13,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r12,%r13,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%r13,8)
    incq    %r13
    jmp     .Lj_scalar
.Li_next:
    incq    %rcx
    jmp     .Li_loop

.Lnext_k:
    incq    %r8
    addq    %r9, %r10
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   lu, .-lu

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
