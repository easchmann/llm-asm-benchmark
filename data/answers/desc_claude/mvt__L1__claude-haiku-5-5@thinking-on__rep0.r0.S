    .text
    .globl mvt
    .type  mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Arguments (System V):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]     (row-wise, SSE2 packed)
# Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]     (row-streaming axpy, SSE2 packed)

mvt:
    push    %r12
    push    %r13
    push    %r14

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10              # r10 = n
    xor     %r11, %r11              # r11 = i (row index)
    mov     %r9, %r12               # r12 = pointer to row i of A

# ---------------------------------------------------------------
# Part 1: row-wise dot products
# ---------------------------------------------------------------
.Lrow:
    cmp     %r10, %r11
    jge     .Lpart2

    xorpd   %xmm0, %xmm0            # accumulator A
    xorpd   %xmm1, %xmm1            # accumulator B
    xor     %rax, %rax              # rax = j
    lea     -4(%r10), %r13          # r13 = n-4 (last start index for 4-wide block)

.Lj4:
    cmp     %r13, %rax
    jg      .Lreduce                # if j > n-4, no more 4-wide blocks

    movupd  (%r12,%rax,8), %xmm2
    movupd  (%rcx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0

    movupd  16(%r12,%rax,8), %xmm4
    movupd  16(%rcx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1

    add     $4, %rax
    jmp     .Lj4

.Lreduce:
    addpd   %xmm1, %xmm0            # combine accumulators
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # xmm1.low = high lane of xmm0
    addsd   %xmm1, %xmm0            # xmm0.low = horizontal sum

.Ltail1:
    cmp     %r10, %rax
    jge     .Lrowend
    movsd   (%r12,%rax,8), %xmm2
    mulsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    jmp     .Ltail1

.Lrowend:
    movsd   (%rsi,%r11,8), %xmm2    # x1[i]
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi,%r11,8)

    inc     %r11
    lea     (%r12,%r10,8), %r12     # advance to next row
    jmp     .Lrow

# ---------------------------------------------------------------
# Part 2: x2[i] += A[j][i] * y_2[j], iterating rows j of A
# ---------------------------------------------------------------
.Lpart2:
    xor     %r11, %r11              # r11 = j
    mov     %r9, %r12               # r12 = pointer to row j of A

.Ljrow:
    cmp     %r10, %r11
    jge     .Ldone

    movsd   (%r8,%r11,8), %xmm7     # y_2[j]
    unpcklpd %xmm7, %xmm7           # broadcast to both lanes

    xor     %r13, %r13              # r13 = i
    lea     -2(%r10), %r14          # r14 = n-2

.Li2:
    cmp     %r14, %r13
    jg      .Litail

    movupd  (%r12,%r13,8), %xmm0    # A[j][i..i+1]
    mulpd   %xmm7, %xmm0
    movupd  (%rdx,%r13,8), %xmm1    # x2[i..i+1]
    addpd   %xmm0, %xmm1
    movupd  %xmm1, (%rdx,%r13,8)

    add     $2, %r13
    jmp     .Li2

.Litail:
    cmp     %r10, %r13
    jge     .Ljnext
    movsd   (%r12,%r13,8), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   (%rdx,%r13,8), %xmm0
    movsd   %xmm0, (%rdx,%r13,8)
    inc     %r13
    jmp     .Litail

.Ljnext:
    inc     %r11
    lea     (%r12,%r10,8), %r12
    jmp     .Ljrow

# ---------------------------------------------------------------
.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
