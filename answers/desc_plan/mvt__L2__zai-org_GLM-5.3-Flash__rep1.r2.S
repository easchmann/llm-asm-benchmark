# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1 += A * y_1      (row-major A, row-wise dot products)
# x2 += A^T * y_2    (rank-1 update loop, A still traversed row-major)
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Implementation note: the previous AVX version caused SIGILL on the test
# machine, so this version deliberately restricts itself to SSE2 (which is
# guaranteed on every x86-64 CPU) and avoids every instruction that could
# be missing at runtime.  Only the baseline integer/SSE2 ISA is used.
#
# Register usage:
#   rbx = n                     (callee-saved)
#   r12 = A base                (callee-saved)
#   r13 = x1 base               (callee-saved)
#   r14 = x2 base               (callee-saved)
#   r10 = base of current row of A (advanced by n*8 bytes per iteration)
#   r11 = n & ~1  (number of whole 2-element groups, for SSE2)
#   rsi = outer index i
#   rax = inner index j
#   r8  = y_2 pointer (advanced by 8 per outer iteration of loop 2)
#   rcx = y_1 base (loop 1)
#   xmm0 = vector accumulator / broadcast of y_2[i]
#   xmm1, xmm2 = operands, xmm3 = scalar tail partial (loop 1 only)

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        # Arguments:
        #   rdi = n
        #   rsi = x1
        #   rdx = x2
        #   rcx = y_1
        #   r8  = y_2
        #   r9  = A
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        mov     %rdi, %rbx              # rbx = n
        mov     %r9,  %r12              # r12 = A
        mov     %rsi, %r13              # r13 = x1
        mov     %rdx, %r14              # r14 = x2
        mov     %r12, %r10              # r10 = A (row base, advanced each iter)

        mov     %rbx, %r11              # r11 = n & ~1 (whole pairs)
        and     $-2,  %r11

# ------------------------------------------------------------------
# Loop 1:  x1[i] += sum_j A[i][j] * y_1[j]
# ------------------------------------------------------------------
        xor     %esi, %esi              # i = 0
.L1_outer:
        cmp     %rbx, %rsi
        jae     .L1_done

        pxor    %xmm0, %xmm0            # vector accumulator for this row
        pxor    %xmm3, %xmm3            # scalar tail partial for this row
        xor     %eax, %eax              # j = 0

.L1_vec:
        cmp     %r11, %rax
        jae     .L1_tail
        movupd  (%r10,%rax,8), %xmm1    # A[i][j], A[i][j+1]
        movupd  (%rcx,%rax,8), %xmm2    # y_1[j], y_1[j+1]
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0
        add     $2,   %rax
        jmp     .L1_vec

.L1_tail:
        cmp     %rbx, %rax
        jae     .L1_hsum
        movsd   (%r10,%rax,8), %xmm1    # A[i][j]
        mulsd   (%rcx,%rax,8), %xmm1    # * y_1[j]
        addsd   %xmm1, %xmm3
        inc     %rax
        jmp     .L1_tail

.L1_hsum:
        # horizontal sum of the 2-lane accumulator
        movapd  %xmm0, %xmm1
        unpckhpd %xmm0, %xmm1           # both lanes = high lane
        addsd   %xmm0, %xmm1            # low lane = lane0 + lane1

        addsd   %xmm3, %xmm1            # add scalar tail partial
        addsd   (%r13,%rsi,8), %xmm1    # add existing x1[i]
        movsd   %xmm1, (%r13,%rsi,8)    # store back

        lea     (%r10,%rbx,8), %r10     # next row of A
        inc     %rsi
        jmp     .L1_outer

.L1_done:

# ------------------------------------------------------------------
# Loop 2:  x2[j] += A[i][j] * y_2[i]   for all i, j
#          (rank-1 update formulation; A traversed row-major)
# ------------------------------------------------------------------
        mov     %r12, %r10              # restart row base at A
        xor     %esi, %esi              # i = 0
.L2_outer:
        cmp     %rbx, %rsi
        jae     .L2_done

        movsd   (%r8), %xmm0            # y_2[i]
        unpcklpd %xmm0, %xmm0           # broadcast to both lanes
        add     $8,   %r8

        xor     %eax, %eax              # j = 0

.L2_vec:
        cmp     %r11, %rax
        jae     .L2_tail
        movupd  (%r10,%rax,8), %xmm1    # A[i][j..j+1]
        movupd  (%r14,%rax,8), %xmm2    # x2[j..j+1]
        mulpd   %xmm0, %xmm1
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%r14,%rax,8)    # store back
        add     $2,   %rax
        jmp     .L2_vec

.L2_tail:
        cmp     %rbx, %rax
        jae     .L2_next
        movsd   (%r10,%rax,8), %xmm1    # A[i][j]
        mulsd   %xmm0, %xmm1            # * y_2[i]
        movsd   (%r14,%rax,8), %xmm2    # x2[j]
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%r14,%rax,8)
        inc     %rax
        jmp     .L2_tail

.L2_next:
        lea     (%r10,%rbx,8), %r10     # next row of A
        inc     %rsi
        jmp     .L2_outer

.L2_done:
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   mvt, .-mvt
