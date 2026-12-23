# x86-64 AT&T syntax, SysV ABI
# long cholesky(long n, double *A)
#
# Computes an in-place Cholesky decomposition of the n x n matrix A
# (row-major, lower triangle only used/written), matching the
# algorithm given in the problem statement. Returns 0 on success,
# or j+1 if the pivot at column j is not strictly positive.

    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    # rdi = n, rsi = A  (incoming)
    mov     %rdi, %r8          # r8 = n
    mov     %rsi, %r9          # r9 = A
    xor     %r10, %r10         # r10 = j = 0

.Louter:
    cmp     %r8, %r10
    jge     .Ldone             # if j >= n, done

    # rowJ (rcx) = A + j*n   (pointer, element units handled via *8 below)
    mov     %r10, %rax
    imul    %r8, %rax          # rax = j*n
    lea     (%r9,%rax,8), %rcx # rcx = &A[j][0]

    # pointer to A[j][j]
    lea     (%rcx,%r10,8), %rdx
    movsd   (%rdx), %xmm0      # xmm0 = d = A[j][j]

    xor     %rax, %rax         # k = 0
.Ld_sum_loop:
    cmp     %r10, %rax
    jge     .Ld_sum_done
    movsd   (%rcx,%rax,8), %xmm1   # A[j][k]
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Ld_sum_loop
.Ld_sum_done:

    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0       # compare d (xmm0) with 0
    jbe     .Lfail             # if not d > 0, fail

    sqrtsd  %xmm0, %xmm0       # xmm0 = sqrt(d) = A[j][j] going forward
    movsd   %xmm0, (%rdx)      # store A[j][j]

    # inner loop: i = j+1 .. n-1
    lea     1(%r10), %r11      # r11 = i

.Linner:
    cmp     %r8, %r11
    jge     .Lnext_j

    # rowI (rsi) = A + i*n
    mov     %r11, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %rsi # rsi = &A[i][0]

    lea     (%rsi,%r10,8), %rdx  # &A[i][j]
    movsd   (%rdx), %xmm1

    xor     %rax, %rax          # k = 0
.Lrow_sum_loop:
    cmp     %r10, %rax
    jge     .Lrow_sum_done
    movsd   (%rsi,%rax,8), %xmm2   # A[i][k]
    movsd   (%rcx,%rax,8), %xmm3   # A[j][k]
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    inc     %rax
    jmp     .Lrow_sum_loop
.Lrow_sum_done:
    divsd   %xmm0, %xmm1        # divide by A[j][j]
    movsd   %xmm1, (%rdx)       # store A[i][j]

    inc     %r11
    jmp     .Linner

.Lnext_j:
    inc     %r10
    jmp     .Louter

.Ldone:
    xor     %rax, %rax
    ret

.Lfail:
    lea     1(%r10), %rax       # return j+1
    ret

    .size cholesky, .-cholesky
