# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# SysV arguments:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# For each row i of A:
#   x1[i] += sum_j A[i][j] * y_1[j]          (dot product)
#   x2[j] += A[i][j] * y_2[i]   for all j    (axpy)

    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Lret

    mov     %rdi, %r12              # r12 = n
    xor     %r13, %r13              # r13 = i
    mov     %r9, %r14               # r14 = pointer to row i of A

.Lrow:
    # xmm1 = broadcast y_2[i]
    movsd   (%r8,%r13,8), %xmm1
    unpcklpd %xmm1, %xmm1

    xorpd   %xmm0, %xmm0            # xmm0 = dot accumulator (2 lanes)
    xor     %r15, %r15              # r15 = j

    # ---- vectorized body: process pairs (j, j+1) while j+1 < n ----
.Lvec:
    lea     1(%r15), %rbx
    cmp     %r12, %rbx
    jge     .Ltail

    movupd  (%r14,%r15,8), %xmm2    # A[i][j..j+1]
    movupd  (%rcx,%r15,8), %xmm3    # y_1[j..j+1]
    mulpd   %xmm2, %xmm3
    addpd   %xmm3, %xmm0            # dot += A * y_1

    movapd  %xmm2, %xmm5
    mulpd   %xmm1, %xmm5            # A * y_2[i]
    movupd  (%rdx,%r15,8), %xmm4    # x2[j..j+1]
    addpd   %xmm5, %xmm4
    movupd  %xmm4, (%rdx,%r15,8)

    add     $2, %r15
    jmp     .Lvec

    # ---- scalar tail: one remaining element when n is odd ----
.Ltail:
    cmp     %r12, %r15
    jge     .Lfinish

    movsd   (%r14,%r15,8), %xmm2
    movsd   (%rcx,%r15,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0            # low lane accumulates

    movapd  %xmm2, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   (%rdx,%r15,8), %xmm4
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%rdx,%r15,8)

.Lfinish:
    # horizontal sum of xmm0 into low lane (SSE2 only, no haddpd)
    movapd  %xmm0, %xmm2
    unpckhpd %xmm2, %xmm2
    addsd   %xmm2, %xmm0

    # x1[i] += dot
    movsd   (%rsi,%r13,8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi,%r13,8)

    # advance to next row
    lea     (%r14,%r12,8), %r14
    inc     %r13
    cmp     %r12, %r13
    jl      .Lrow

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
