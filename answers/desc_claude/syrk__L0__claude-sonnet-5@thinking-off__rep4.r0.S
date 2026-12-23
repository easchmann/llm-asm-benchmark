# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# for (i = 0; i < n; i++) {
#   for (j = 0; j <= i; j++) C[i*n+j] *= beta;
#   for (k = 0; k < m; k++)
#     for (j = 0; j <= i; j++) C[i*n+j] += alpha * A[i*m+k] * A[j*m+k];
# }

    .text
    .globl syrk
    .type syrk, @function
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = m
    movq    %rdx, %r10         # r10 = C
    movq    %rcx, %r11         # r11 = A

    movsd   %xmm0, %xmm2       # xmm2 = alpha
    movsd   %xmm1, %xmm3       # xmm3 = beta
    vbroadcastsd %xmm3, %ymm4  # ymm4 = beta broadcast (used for scaling)

    xorq    %r12, %r12         # i = 0

.i_loop:
    cmpq    %r8, %r12
    jge     .done

    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %r13     # r13 = &C[i*n]

    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r14     # r14 = &A[i*m]

    movq    %r12, %rbp
    incq    %rbp                    # rbp = i+1 = count of columns to touch

    # ---- scale row by beta ----
    xorq    %r15, %r15
.scale_loop:
    movq    %rbp, %rax
    subq    %r15, %rax
    cmpq    $4, %rax
    jl      .scale_tail
    vmovupd (%r13,%r15,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%r15,8)
    addq    $4, %r15
    jmp     .scale_loop
.scale_tail:
    cmpq    %rbp, %r15
    jge     .scale_done
    movsd   (%r13,%r15,8), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, (%r13,%r15,8)
    incq    %r15
    jmp     .scale_tail
.scale_done:

    # ---- accumulate over k ----
    xorq    %rbx, %rbx              # k = 0
.k_loop:
    cmpq    %r9, %rbx
    jge     .i_next

    movsd   (%r14,%rbx,8), %xmm6    # A[i*m+k]
    mulsd   %xmm2, %xmm6            # alpha * A[i*m+k]
    vbroadcastsd %xmm6, %ymm6       # broadcast scalar factor

    xorq    %r15, %r15              # j = 0
.j_loop:
    movq    %rbp, %rax
    subq    %r15, %rax
    cmpq    $4, %rax
    jl      .j_tail

    # Load A[j*m+k], A[(j+1)*m+k], A[(j+2)*m+k], A[(j+3)*m+k] (strided by m)
    movq    %r15, %rax
    imulq   %r9, %rax
    addq    %rbx, %rax
    leaq    (%r11,%rax,8), %rcx     # &A[j*m+k]
    leaq    (%r9,%r9,0), %rdx       # dummy to avoid warnings (unused)

    movsd   (%rcx), %xmm7
    movsd   (%rcx,%r9,8), %xmm8
    leaq    (%rcx,%r9,8), %rdx
    leaq    (%rdx,%r9,8), %rdx
    movsd   (%rdx), %xmm9
    leaq    (%rdx,%r9,8), %rdx
    movsd   (%rdx), %xmm10

    vunpcklpd %xmm8, %xmm7, %xmm13     # [a_j, a_j+1]
    vunpcklpd %xmm10, %xmm9, %xmm14    # [a_j+2, a_j+3]
    vinsertf128 $1, %xmm14, %ymm13, %ymm11

    vmulpd  %ymm6, %ymm11, %ymm12
    vmovupd (%r13,%r15,8), %ymm13
    vaddpd  %ymm12, %ymm13, %ymm13
    vmovupd %ymm13, (%r13,%r15,8)

    addq    $4, %r15
    jmp     .j_loop

.j_tail:
    cmpq    %rbp, %r15
    jge     .j_done

    movq    %r15, %rax
    imulq   %r9, %rax
    addq    %rbx, %rax
    movsd   (%r11,%rax,8), %xmm7
    mulsd   %xmm6, %xmm7

    movsd   (%r13,%r15,8), %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm8, (%r13,%r15,8)

    incq    %r15
    jmp     .j_tail

.j_done:
    incq    %rbx
    jmp     .k_loop

.i_next:
    incq    %r12
    jmp     .i_loop

.done:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size syrk, .-syrk
