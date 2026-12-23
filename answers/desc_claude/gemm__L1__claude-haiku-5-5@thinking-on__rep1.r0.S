# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Each element is computed as C = (beta*C) followed by, for each k,
# C += (alpha*A[i][k]) * B[k][j], in the same order as the reference,
# without FMA. Packed SSE2 is used, with a scalar tail for odd sizes.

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
    mov     %rcx, %r13              # r13 = C (current row base)
    mov     %r8,  %r14              # r14 = A (current row base)
    mov     %r9,  %r15              # r15 = B (base)

    # ---------------- Phase 1: C[x] *= beta for all ni*nj elements ----------------
    unpcklpd %xmm1, %xmm1           # xmm1 = {beta, beta}

    mov     %r10, %rcx
    imul    %r11, %rcx              # rcx = ni*nj (element count)
    mov     %r13, %rbp              # rbp = write pointer

p1_vec:
    cmp     $2, %rcx
    jb      p1_tail
    movupd  (%rbp), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  %xmm2, (%rbp)
    add     $16, %rbp
    sub     $2, %rcx
    jmp     p1_vec

p1_tail:
    test    %rcx, %rcx
    jz      p1_done
    movsd   (%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbp)

p1_done:

    # ---------------- Phase 2: accumulate alpha*A*B into C ----------------
    mov     %r10, %rbx              # rbx = rows remaining (ni)
    mov     %r11, %rdx
    shl     $3, %rdx                # rdx = nj*8 (byte stride of a row of B / C)
    mov     %r12, %rax
    shl     $3, %rax                # rax = nk*8 (byte stride of a row of A)

row_loop:
    test    %rbx, %rbx
    jz      all_done

    mov     %r12, %rbp              # rbp = k remaining (nk)
    mov     %r14, %r8               # r8  = &A[i][0]
    mov     %r15, %r9               # r9  = &B[0][0]

k_loop:
    test    %rbp, %rbp
    jz      k_done

    # t = alpha * A[i][k], broadcast to both lanes
    movsd   (%r8), %xmm2
    mulsd   %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    mov     %r13, %rdi              # rdi = &C[i][0]
    mov     %r9,  %rsi              # rsi = &B[k][0]
    mov     %r11, %rcx              # rcx = columns remaining (nj)

j_vec:
    cmp     $2, %rcx
    jb      j_tail
    movupd  (%rsi), %xmm3           # B[k][j..j+1]
    mulpd   %xmm2, %xmm3            # t * B
    movupd  (%rdi), %xmm4           # C[i][j..j+1]
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%rdi)
    add     $16, %rsi
    add     $16, %rdi
    sub     $2, %rcx
    jmp     j_vec

j_tail:
    test    %rcx, %rcx
    jz      j_done
    movsd   (%rsi), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rdi), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi)

j_done:
    add     $8, %r8                 # next A[i][k]
    add     %rdx, %r9               # next row of B
    dec     %rbp
    jmp     k_loop

k_done:
    add     %rdx, %r13              # next row of C
    add     %rax, %r14              # next row of A
    dec     %rbx
    jmp     row_loop

all_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size  gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
