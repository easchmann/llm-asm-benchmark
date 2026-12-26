    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Part 1: x1[i] += sum_j A[i*n+j] * y_1[j]   (row-wise dot products)
# Part 2: x2[i] += sum_j A[j*n+i] * y_2[j]   (computed as x2 += y_2[j] * row_j,
#                                             which streams A row by row)

mvt:
    push    %rbx
    push    %r12
    push    %r13

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10              # r10 = n

    # ------------------------------------------------------------
    # Part 1: rows
    # ------------------------------------------------------------
    xor     %r11, %r11              # r11 = i
.Lrow:
    mov     %r11, %rax
    imul    %r10, %rax              # rax = i*n
    lea     (%r9,%rax,8), %r12      # r12 = &A[i*n]

    xorpd   %xmm0, %xmm0            # acc0
    xorpd   %xmm1, %xmm1            # acc1

    mov     %r10, %r13
    and     $-4, %r13               # r13 = n rounded down to multiple of 4
    xor     %rbx, %rbx              # rbx = j

.Ljl4:
    cmp     %r13, %rbx
    jge     .Ljpair
    movupd  (%r12,%rbx,8), %xmm2
    movupd  (%rcx,%rbx,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%r12,%rbx,8), %xmm4
    movupd  16(%rcx,%rbx,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    add     $4, %rbx
    jmp     .Ljl4

.Ljpair:
    lea     2(%rbx), %rax
    cmp     %r10, %rax
    jg      .Ljtail
    movupd  (%r12,%rbx,8), %xmm2
    movupd  (%rcx,%rbx,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    add     $2, %rbx

.Ljtail:
    cmp     %r10, %rbx
    jge     .Ljreduce
    movsd   (%r12,%rbx,8), %xmm2
    mulsd   (%rcx,%rbx,8), %xmm2
    addsd   %xmm2, %xmm0

.Ljreduce:
    addpd   %xmm1, %xmm0           # combine accumulators
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1          # xmm1 low = high lane of xmm0
    addsd   %xmm1, %xmm0           # xmm0 low = dot product

    movsd   (%rsi,%r11,8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi,%r11,8)   # x1[i] += dot

    inc     %r11
    cmp     %r10, %r11
    jl      .Lrow

    # ------------------------------------------------------------
    # Part 2: x2 += sum_j y_2[j] * A[j][:]
    # ------------------------------------------------------------
    xor     %r11, %r11              # r11 = j
.Lcol:
    movsd   (%r8,%r11,8), %xmm1
    unpcklpd %xmm1, %xmm1           # broadcast y_2[j] to both lanes

    mov     %r11, %rax
    imul    %r10, %rax
    lea     (%r9,%rax,8), %r12      # r12 = &A[j*n]

    mov     %r10, %r13
    and     $-2, %r13               # r13 = n rounded down to even
    xor     %rbx, %rbx              # rbx = i

.Lci2:
    cmp     %r13, %rbx
    jge     .Lci1
    movupd  (%r12,%rbx,8), %xmm2
    mulpd   %xmm1, %xmm2
    movupd  (%rdx,%rbx,8), %xmm3
    addpd   %xmm2, %xmm3
    movupd  %xmm3, (%rdx,%rbx,8)
    add     $2, %rbx
    jmp     .Lci2

.Lci1:
    cmp     %r10, %rbx
    jge     .Lcnext
    movsd   (%r12,%rbx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rdx,%rbx,8), %xmm2
    movsd   %xmm2, (%rdx,%rbx,8)

.Lcnext:
    inc     %r11
    cmp     %r10, %r11
    jl      .Lcol

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
