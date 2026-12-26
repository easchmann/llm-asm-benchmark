    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# For each row i:
#     t = y_2[i]
#     s = sum_j A[i][j] * y_1[j]
#     x2[j] += A[i][j] * t          for all j
#     x1[i] += s

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r11              # r11 = n
    movq    %rdi, %rdi              # placeholder kept for clarity
    andq    $-2, %rdi               # rdi = n & ~1 (vector limit)
    xorq    %r10, %r10              # r10 = i

.Louter:
    movsd   (%r8,%r10,8), %xmm15    # t = y_2[i]
    unpcklpd %xmm15, %xmm15         # broadcast t to both lanes

    xorpd   %xmm14, %xmm14          # vector accumulator for s
    xorpd   %xmm13, %xmm13          # scalar accumulator for s
    xorq    %rax, %rax              # j = 0

.Linner2:
    cmpq    %rdi, %rax
    jge     .Ltail
    movupd  (%r9,%rax,8), %xmm0     # a = A[i][j..j+1]
    movupd  (%rcx,%rax,8), %xmm1    # y_1[j..j+1]
    movupd  (%rdx,%rax,8), %xmm2    # x2[j..j+1]

    movapd  %xmm0, %xmm3
    mulpd   %xmm1, %xmm3            # a * y_1
    addpd   %xmm3, %xmm14           # s += a * y_1

    mulpd   %xmm15, %xmm0           # a * t
    addpd   %xmm0, %xmm2            # x2 += a * t
    movupd  %xmm2, (%rdx,%rax,8)

    addq    $2, %rax
    jmp     .Linner2

.Ltail:
    cmpq    %r11, %rax
    jge     .Lrowdone
    movsd   (%r9,%rax,8), %xmm0     # a = A[i][j]
    movsd   (%rcx,%rax,8), %xmm1    # y_1[j]
    movsd   (%rdx,%rax,8), %xmm2    # x2[j]

    movapd  %xmm0, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm13           # s += a * y_1

    mulsd   %xmm15, %xmm0           # a * t
    addsd   %xmm0, %xmm2            # x2 += a * t
    movsd   %xmm2, (%rdx,%rax,8)

.Lrowdone:
    # horizontal sum of xmm14 into xmm13
    movapd  %xmm14, %xmm0
    unpckhpd %xmm0, %xmm0           # xmm0 = [hi, hi]
    addsd   %xmm0, %xmm14           # xmm14.lo = lo + hi
    addsd   %xmm14, %xmm13          # xmm13 = s

    # x1[i] += s
    movsd   (%rsi,%r10,8), %xmm0
    addsd   %xmm13, %xmm0
    movsd   %xmm0, (%rsi,%r10,8)

    # advance to next row of A
    leaq    (%r9,%r11,8), %r9       # A += n * 8
    incq    %r10
    cmpq    %r11, %r10
    jl      .Louter

.Ldone:
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
