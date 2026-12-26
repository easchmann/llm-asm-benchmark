# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Uses SSE2 (2 doubles per vector) with a scalar tail. No FMA is used, so the
# rounding matches the reference C expression evaluated left to right.

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10              # r10 = ni
    mov     %rsi, %r11              # r11 = nj
    mov     %rdx, %r12              # r12 = nk

    # ---- Phase 1: C[idx] *= beta for all idx in [0, ni*nj) ----
    mov     %r10, %rax
    imul    %r11, %rax              # rax = N = ni*nj
    unpcklpd %xmm1, %xmm1           # xmm1 = {beta, beta}

    xor     %rbx, %rbx              # idx = 0
scale2:
    lea     2(%rbx), %rsi
    cmp     %rax, %rsi
    jg      scale1                  # fewer than 2 elements left
    movupd  (%rcx,%rbx,8), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%rcx,%rbx,8)
    add     $2, %rbx
    jmp     scale2
scale1:
    cmp     %rax, %rbx
    jge     scale_done
    movsd   (%rcx,%rbx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rbx,8)
    inc     %rbx
    jmp     scale1
scale_done:

    # ---- Phase 2: accumulation ----
    xor     %r13, %r13              # i = 0
i_loop:
    cmp     %r10, %r13
    jge     done

    xor     %r14, %r14              # k = 0
k_loop:
    cmp     %r12, %r14
    jge     i_next

    # xmm2 = broadcast(alpha * A[i*nk + k])
    mov     %r13, %rax
    imul    %r12, %rax              # i*nk
    add     %r14, %rax              # i*nk + k
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm0, %xmm2            # alpha * A[i][k]
    unpcklpd %xmm2, %xmm2

    # rsi = &B[k*nj]
    mov     %r14, %rbx
    imul    %r11, %rbx              # k*nj
    lea     (%r9,%rbx,8), %rsi

    # rdi = &C[i*nj]
    mov     %r13, %rbp
    imul    %r11, %rbp              # i*nj
    lea     (%rcx,%rbp,8), %rdi

    xor     %r15, %r15              # j = 0
j2:
    lea     2(%r15), %rax
    cmp     %r11, %rax
    jg      j1
    movupd  (%rsi,%r15,8), %xmm3    # B[k][j..j+1]
    mulpd   %xmm2, %xmm3            # (alpha*A) * B
    movupd  (%rdi,%r15,8), %xmm4    # C[i][j..j+1]
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%rdi,%r15,8)
    add     $2, %r15
    jmp     j2
j1:
    cmp     %r11, %r15
    jge     j_done
    movsd   (%rsi,%r15,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rdi,%r15,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi,%r15,8)
    inc     %r15
    jmp     j1
j_done:
    inc     %r14
    jmp     k_loop

i_next:
    inc     %r13
    jmp     i_loop

done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size  gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
