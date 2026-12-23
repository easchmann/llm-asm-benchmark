# trmm.s
# void trmm(long m, long n, double alpha, const double *A, double *B)

.text
.globl trmm
.p2align 4

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp
    vmovapd %ymm6, 16(%rsp)
    vmovapd %ymm7, (%rsp)

    # %rdi=m, %rsi=n, %xmm0=alpha, %rdx=A, %rcx=B
    movq    %rdi, %r14
    movq    %rsi, %r15
    vmovddup %xmm0, %ymm3
    movq    %rdx, %r12
    movq    %rcx, %r13

    cmpq    $0, %r14
    jle     .L_done
    cmpq    $0, %r15
    jle     .L_done

    # r10 = m*8, r11 = n*8
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %r10
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r11

    xorq    %rcx, %rcx
.L_i_loop:
    cmpq    %rcx, %r14
    jge     .L_done

    # n/4
    movq    %r15, %rax
    shrq    $2, %rax
    movq    %rax, %r8
    xorq    %r9, %r9
.L_j_loop:
    cmpq    %r8, %r9
    jge     .L_rem

    # j_off = r9 * 32
    movq    %r9, %rax
    shlq    $5, %rax
    movq    %rax, %rbx

    # &B[i][j_off/8 ..]
    movq    %rcx, %rax
    imulq   %r11, %rax
    addq    %rbx, %rax
    leaq    (%r13, %rax, 1), %rax
    vmovapd (%rax), %ymm0
    movq    %rax, %rbx

    # k = i+1
    leaq    1(%rcx), %r9
    cmpq    %r14, %r9
    jge     .L_store

    # &A[k][i]
    movq    %r9, %rax
    imulq   %r10, %rax
    movq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %rdx, %rax
    leaq    (%r12, %rax, 1), %rax

    # &B[k][j_off/8]
    movq    %r9, %rdx
    imulq   %r11, %rdx
    addq    %rbx, %rdx
    leaq    (%r13, %rdx, 1), %rdx

.L_k_loop:
    vmovddup (%rax), %ymm2
    vmovapd  (%rdx), %ymm1
    vmulpd   %ymm1, %ymm2, %ymm1
    vaddpd   %ymm1, %ymm0, %ymm0
    addq     %r10, %rax
    addq     %r11, %rdx
    incq     %r9
    cmpq     %r14, %r9
    jl       .L_k_loop

.L_store:
    vmulpd   %ymm3, %ymm0, %ymm0
    vmovapd  %ymm0, (%rbx)
    incq     %r9
    jmp      .L_j_loop

.L_rem:
    # j = n/4 * 4
    movq    %r8, %rax
    shlq    $2, %rax
    movq    %rax, %r9
.L_rem_loop:
    cmpq    %r15, %r9
    jge     .L_next_i

    # j_off = r9 * 8
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %rax, %rbx

    # &B[i][j]
    movq    %rcx, %rdx
    imulq   %r11, %rdx
    addq    %rbx, %rdx
    leaq    (%r13, %rdx, 1), %rdx
    movsd   (%rdx), %xmm0

    # k = i+1
    leaq    1(%rcx), %r10
    cmpq    %r14, %r10
    jge     .L_end_k_rem

.L_k_rem:
    # &A[k][i] = r12 + (k*m + i)*8
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    leaq    (%r12, %rax, 8), %rax

    # &B[k][j] = r13 + (k*n + j)*8
    movq    %r10, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    leaq    (%r13, %rdx, 8), %rdx

    movsd   (%rax), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    cmpq    %r14, %r10
    jl      .L_k_rem

.L_end_k_rem:
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%rdx)

    incq    %r9
    jmp     .L_rem_loop

.L_next_i:
    incq    %rcx
    jmp     .L_i_loop

.L_done:
    vzeroupper
    vmovapd 16(%rsp), %ymm6
    vmovapd (%rsp), %ymm7
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
