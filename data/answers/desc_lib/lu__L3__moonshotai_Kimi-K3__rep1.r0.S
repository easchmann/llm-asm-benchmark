    .text
    .globl  lu
    .type   lu, @function

/*----------------------------------------------------------
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv   (System V)
 *
 * Register plan (callee-saved):
 *   r12 = n,  r13 = A,  r14 = ipiv
 *   rbx = k,  rbp = &A[k*n] (row k base)
 *   r15 = return value (first zero column + 1, 0 if none)
 *   r11 = 8*n (row stride in bytes)
 *---------------------------------------------------------*/
lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    movq    %rdx, %r14              # ipiv
    movq    %rdi, %r11
    shlq    $3, %r11                # 8*n = row stride in bytes
    movq    %rsi, %rbp              # &A[0*n]
    xorl    %ebx, %ebx              # k = 0
    xorl    %r15d, %r15d            # result = 0

    vmovdqu .Labsmask(%rip), %xmm15 # 0x7fffffffffffffff in both lanes

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* ---------- pivot search in column k, rows k..n-1 ---------- */
    vmovsd  (%rbp,%rbx,8), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1    # max = |A[k][k]|
    movq    %rbx, %rax              # p = k
    leaq    1(%rbx), %rcx           # i = k+1
    cmpq    %r12, %rcx
    jge     .Lpiv_done
    leaq    (%rbp,%rbx,8), %rdx
    addq    %r11, %rdx              # rdx = &A[i*n + k]
.Lpiv_loop:
    vmovsd  (%rdx), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    # v = |A[i][k]|
    vucomisd %xmm1, %xmm0           # v ? max
    jbe     .Lpiv_skip              # keep first row on ties
    vmovapd %xmm0, %xmm1            # max = v
    movq    %rcx, %rax              # p = i
.Lpiv_skip:
    incq    %rcx
    addq    %r11, %rdx
    cmpq    %r12, %rcx
    jl      .Lpiv_loop
.Lpiv_done:
    movq    %rax, (%r14,%rbx,8)     # ipiv[k] = p

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1           # max == 0.0 ?
    jne     .Lhave_pivot

    /* ---------- zero column: no swap, no divide ---------- */
    testq   %r15, %r15
    jne     .Lnext
    leaq    1(%rbx), %r15           # remember first zero column (k+1)
    jmp     .Lnext

.Lhave_pivot:
    /* ---------- swap rows k and p over full length ---------- */
    cmpq    %rbx, %rax
    je      .Lswap_done
    movq    %rax, %rdx
    imulq   %r11, %rdx
    addq    %r13, %rdx              # rdx = &A[p*n]
    xorl    %ecx, %ecx              # j = 0
.Lswap_vec:
    leaq    4(%rcx), %r10
    cmpq    %r12, %r10
    jg      .Lswap_tail
    vmovupd (%rbp,%rcx,8), %ymm0
    vmovupd (%rdx,%rcx,8), %ymm1
    vmovupd %ymm1, (%rbp,%rcx,8)
    vmovupd %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lswap_vec
.Lswap_tail:
    cmpq    %r12, %rcx
    jge     .Lswap_done
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmovsd  (%rdx,%rcx,8), %xmm1
    vmovsd  %xmm1, (%rbp,%rcx,8)
    vmovsd  %xmm0, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lswap_tail
.Lswap_done:

    /* ---------- divide column k below diagonal by A[k][k] ---------- */
    vmovsd  (%rbp,%rbx,8), %xmm2    # d = A[k][k]
    leaq    (%rbp,%rbx,8), %rdx
    addq    %r11, %rdx              # &A[(k+1)*n + k]
    leaq    1(%rbx), %rcx           # i = k+1
.Ldiv_loop:
    cmpq    %r12, %rcx
    jge     .Ldiv_done
    vmovsd  (%rdx), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    %r11, %rdx
    incq    %rcx
    jmp     .Ldiv_loop
.Ldiv_done:

    /* ---------- trailing update: A[i][j] -= q * A[k][j] ---------- */
    leaq    1(%rbx), %r9            # i = k+1
    leaq    (%rbp,%r11), %r8        # r8 = &A[i*n]
.Li_loop:
    cmpq    %r12, %r9
    jge     .Li_done
    vbroadcastsd (%r8,%rbx,8), %ymm3 # q = A[i][k]
    leaq    1(%rbx), %rcx           # j = k+1
.Lj_vec:
    leaq    4(%rcx), %r10
    cmpq    %r12, %r10
    jg      .Lj_tail
    vmovupd (%rbp,%rcx,8), %ymm0    # row k
    vmulpd  %ymm3, %ymm0, %ymm1
    vmovupd (%r8,%rcx,8), %ymm2     # row i
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %r12, %rcx
    jge     .Lj_done
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm1
    vmovsd  (%r8,%rcx,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Lj_tail
.Lj_done:
    addq    %r11, %r8
    incq    %r9
    jmp     .Li_loop
.Li_done:

.Lnext:
    incq    %rbx
    addq    %r11, %rbp              # advance to next row base
    jmp     .Lk_loop

.Ldone:
    movq    %r15, %rax
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
