// cholesky.S
// long cholesky(long n, double *A)
//
// System V AMD64 ABI:
//   rdi = n
//   rsi = A
//
// Computes in-place Cholesky factorization (lower triangular) of A,
// column by column. Returns 0 on success, or j+1 (1-based column index)
// if the pivot is not strictly positive.

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          // r12 = n
    mov     %rsi, %r13          // r13 = A
    lea     (,%r12,8), %r14     // r14 = n*8 (row stride in bytes)

    xorpd   %xmm15, %xmm15      // xmm15 = 0.0 constant

    xor     %rbx, %rbx          // j = 0

j_loop:
    cmp     %r12, %rbx
    jge     done                // if j >= n, finished, return 0

    // rowJ = A + j*stride
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %r13, %rax
    mov     %rax, %r15          // r15 = rowJ pointer

    mov     %rbx, %r8
    shl     $3, %r8              // r8 = j*8  (byte offset of column j)

    movsd   (%r15,%r8), %xmm0    // xmm0 = A[j][j]

    // d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
    xorpd   %xmm1, %xmm1
    xor     %r11, %r11           // k = 0
k_sum_d:
    cmp     %rbx, %r11
    jge     k_sum_d_done
    mov     %r11, %rcx
    shl     $3, %rcx
    movsd   (%r15,%rcx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    inc     %r11
    jmp     k_sum_d
k_sum_d_done:

    subsd   %xmm1, %xmm0          // xmm0 = d

    ucomisd %xmm15, %xmm0          // compare d with 0.0
    ja      d_ok                   // if d > 0, continue
    // not (d > 0): return j+1
    lea     1(%rbx), %rax
    jmp     epilogue
d_ok:
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r15,%r8)      // A[j][j] = sqrt(d)

    lea     1(%rbx), %r10          // i = j+1
i_loop:
    cmp     %r12, %r10
    jge     i_loop_done

    mov     %r10, %rax
    imul    %r14, %rax
    add     %r13, %rax
    mov     %rax, %r9              // r9 = rowI pointer

    xorpd   %xmm3, %xmm3            // s = 0
    xor     %r11, %r11
k_sum_s:
    cmp     %rbx, %r11
    jge     k_sum_s_done
    mov     %r11, %rcx
    shl     $3, %rcx
    movsd   (%r9,%rcx), %xmm4
    movsd   (%r15,%rcx), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    inc     %r11
    jmp     k_sum_s
k_sum_s_done:

    movsd   (%r9,%r8), %xmm4        // A[i][j]
    subsd   %xmm3, %xmm4
    divsd   %xmm0, %xmm4            // divide by sqrt(d)
    movsd   %xmm4, (%r9,%r8)

    inc     %r10
    jmp     i_loop
i_loop_done:

    inc     %rbx
    jmp     j_loop

done:
    xor     %rax, %rax

epilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
