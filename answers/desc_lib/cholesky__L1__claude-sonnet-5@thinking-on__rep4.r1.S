# cholesky.S
# long cholesky(long n, double *A)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = A
#
# Returns 0 on success, or j+1 (1-based column index) on failure.

.globl cholesky
.text
.type cholesky,@function

cholesky:
    pushq   %r12
    xorl    %ecx, %ecx        # j = 0

.Lj_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone            # if j >= n, return 0

    # r10 = &A[j*n]  (pointer to start of row j)
    movq    %rcx, %r10
    imulq   %rdi, %r10
    leaq    (%rsi,%r10,8), %r10

    # r11 = &A[j][j]
    movq    %rcx, %rax
    leaq    (%r10,%rax,8), %r11
    movsd   (%r11), %xmm0      # xmm0 = A[j][j]

    # sum_{k=0}^{j-1} A[j][k]^2
    xorl    %r9d, %r9d
    xorpd   %xmm1, %xmm1
.Lk_loop1:
    cmpq    %rcx, %r9
    jge     .Lk_loop1_done
    movsd   (%r10,%r9,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %r9
    jmp     .Lk_loop1
.Lk_loop1_done:
    subsd   %xmm1, %xmm0       # d = A[j][j] - sum

    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm0       # compare d (xmm0) to 0.0 (xmm3)
    jbe     .Lfail             # if not (d > 0): fail

    sqrtsd  %xmm0, %xmm0       # xmm0 = sqrt(d)
    movsd   %xmm0, (%r11)      # A[j][j] = sqrt(d)

    # inner loop: i = j+1 .. n-1
    movq    %rcx, %r8
    incq    %r8
.Li_loop:
    cmpq    %rdi, %r8
    jge     .Lj_next

    # r12 = &A[i*n]
    movq    %r8, %r12
    imulq   %rdi, %r12
    leaq    (%rsi,%r12,8), %r12

    movsd   (%r12,%rcx,8), %xmm4  # xmm4 = A[i][j]

    xorl    %r9d, %r9d
    xorpd   %xmm5, %xmm5
.Lk_loop2:
    cmpq    %rcx, %r9
    jge     .Lk_loop2_done
    movsd   (%r12,%r9,8), %xmm6   # A[i][k]
    movsd   (%r10,%r9,8), %xmm7   # A[j][k]
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    incq    %r9
    jmp     .Lk_loop2
.Lk_loop2_done:
    subsd   %xmm5, %xmm4          # s = A[i][j] - sum
    divsd   %xmm0, %xmm4          # s / A[j][j]
    movsd   %xmm4, (%r12,%rcx,8)  # A[i][j] = s

    incq    %r8
    jmp     .Li_loop

.Lj_next:
    incq    %rcx
    jmp     .Lj_loop

.Ldone:
    xorl    %eax, %eax
    popq    %r12
    ret

.Lfail:
    leaq    1(%rcx), %rax
    popq    %r12
    ret

.size cholesky, .-cholesky
