/* long cholesky(long n, double *A)
 * In-place Cholesky factorization of a row-major n x n matrix.
 * Lower triangle (i >= j) is overwritten with L; upper triangle untouched.
 * Returns 0 on success, or k+1 where k is the first failing leading minor.
 * System V AMD64 ABI: rdi = n, rsi = A.
 */

    .text
    .globl cholesky
    .type  cholesky, @function

cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %r13              # r13 = A
    xor     %r14, %r14              # r14 = i = 0

.Li_loop:
    cmp     %r12, %r14
    jge     .Lsuccess

    # r15 = &A[i][0]
    mov     %r14, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %r15

    xor     %rbx, %rbx              # rbx = j = 0

.Lj_loop:
    cmp     %r14, %rbx              # while j <= i
    jg      .Li_next

    # rbp = &A[j][0]
    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rbp

    # xmm0 = s = A[i][j]
    movsd   (%r15,%rbx,8), %xmm0

    # xmm2 = packed partial dot = sum_{k<j} A[i][k]*A[j][k]
    xorpd   %xmm2, %xmm2
    xor     %rcx, %rcx              # rcx = k = 0
    mov     %rbx, %rdx
    and     $-2, %rdx               # rdx = j rounded down to even

.Lk_pair:
    cmp     %rdx, %rcx
    jge     .Lk_pair_done
    movupd  (%r15,%rcx,8), %xmm3
    movupd  (%rbp,%rcx,8), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2
    add     $2, %rcx
    jmp     .Lk_pair

.Lk_pair_done:
    # horizontal add of the two lanes of xmm2
    movapd  %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm2

.Lk_tail:
    cmp     %rbx, %rcx
    jge     .Lk_done
    movsd   (%r15,%rcx,8), %xmm3
    mulsd   (%rbp,%rcx,8), %xmm3
    addsd   %xmm3, %xmm2
    inc     %rcx
    jmp     .Lk_tail

.Lk_done:
    subsd   %xmm2, %xmm0            # s -= dot

    cmp     %r14, %rbx
    je      .Ldiag

    # off-diagonal: L[i][j] = s / L[j][j]
    movsd   (%rbp,%rbx,8), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)
    inc     %rbx
    jmp     .Lj_loop

.Ldiag:
    # require s > 0 (NaN also fails): fail if !(s > 0)
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            # compares xmm0 with 0
    jbe     .Lfail
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)
    jmp     .Li_next                # j == i was the last column for this row

.Li_next:
    inc     %r14
    jmp     .Li_loop

.Lsuccess:
    xor     %eax, %eax
    jmp     .Lreturn

.Lfail:
    lea     1(%r14), %rax           # return i + 1
    
.Lreturn:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
