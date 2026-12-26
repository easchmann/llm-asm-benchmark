    .text
    .globl nrm2
    .type   nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n (>= 1), rsi = x
# returns sqrt(sum over i of x[i]^2) in xmm0
#
# Strategy: single accumulator xmm0 with two double lanes.
# Each iteration loads 2 doubles, squares them, and adds
# element-wise (lane 0 sees even indices, lane 1 odd indices).
# Handles 1 remaining element with movsd/mulsd/addsd.
# Horizontal sum: extract high lane, scalar add, sqrt.

nrm2:
    pxor    %xmm0, %xmm0            # acc = [0, 0]

    movq    %rdi, %rax              # rax = remaining count

.Lloop:
    cmp     $2, %rax
    jb      .Ltail                  # fewer than 2 elements left
    movupd  (%rsi), %xmm1           # load 2 doubles
    mulpd   %xmm1, %xmm1            # square them
    addpd   %xmm1, %xmm0            # accumulate element-wise
    add     $16, %rsi
    sub     $2, %rax
    jmp     .Lloop

.Ltail:                             # 0 <= rax < 2 remaining elements
    test    $1, %rax
    jz      .Lhsum
    movsd   (%rsi), %xmm1           # load last single double
    mulsd   %xmm1, %xmm1            # square it
    addsd   %xmm1, %xmm0            # accumulate into lane 0

.Lhsum:
    # xmm0 = [a, b]; compute a + b in the low lane
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1           # xmm1 = [b, b]
    addsd   %xmm1, %xmm0            # low lane = a + b  (total sum)

    sqrtsd  %xmm0, %xmm0            # sqrt of the total
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
