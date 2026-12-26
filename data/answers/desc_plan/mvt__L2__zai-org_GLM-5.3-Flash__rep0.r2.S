# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Computes:
#   x1[i] += sum_j A[i*n+j] * y_1[j]        (x1 = x1 + A*y_1)
#   x2[j] += A[i*n+j] * y_2[i]              (x2 = x2 + A^T*y_2)
# GNU as, AT&T syntax, x86-64 System V. Uses only plain SSE2 instructions
# (legacy encodings, 128-bit, unaligned-safe), no AVX-512, no FMA3.
#
# Register usage after entry:
#   %rdi = n (constant)
#   %rsi = walking pointer for x1 (advances 8 bytes per row)
#   %rdx = walking pointer for x2 (advances exactly 8*n bytes per row, so it
#          returns to x2[0] at the start of every row)
#   %rcx = walking pointer for y_1 (same walk pattern as %rdx/%r9)
#   %r8  = walking pointer for y_2 (advances 8 bytes per row)
#   %r9  = walking pointer into A (a row is exactly 8*n bytes)
#   %rax = outer loop counter (row index i)
#   %r10 = inner vector-loop counter (n >> 2)
#   %r11 = scalar tail counter (n & 3)
#
# Floating point:
#   %xmm0 = y_2[i] (low lane; replicated into both lanes for the vector update)
#   %xmm1 = vector dot-product accumulator for the current row
#   %xmm3 = scalar accumulator for the tail part of the row dot product
#   %xmm4-6, %xmm7: temporaries

        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        # args: %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
        xor     %rax, %rax              # row index i = 0

.Louter:
        # %r10 = n >> 2 : number of full 2-double blocks in this row
        mov     %rdi, %r10
        shr     $2, %r10
        # %r11 = n & 3 : number of leftover elements in this row
        mov     %rdi, %r11
        and     $3, %r11

        # %xmm0 = y_2[i]; advance y_2 pointer
        movsd   (%r8), %xmm0
        add     $8, %r8
        unpcklpd %xmm0, %xmm0           # xmm0 = {y_2[i], y_2[i]}

        # zero accumulators for this row
        xorpd   %xmm1, %xmm1            # vector partial sum of A[i,*]*y_1
        xorpd   %xmm3, %xmm3            # scalar partial for the tail elements

        # ---- inner vector loop: j in steps of 2 ------------------------------
        test    %r10, %r10
        jz      .Ltail
.Linner_loop:
        movupd  (%r9), %xmm4            # A[i*n+j .. j+1]
        movupd  (%rcx), %xmm5           # y_1[j .. j+1]
        mulpd   %xmm4, %xmm5            # xmm5 = y_1 * A          (raw A kept in xmm4)
        addpd   %xmm5, %xmm1            # accumulate dot product  (xmm1 += xmm5)
        mulpd   %xmm0, %xmm4            # xmm4 = A * y_2[i]       (uses raw A, NOT the product)
        movupd  (%rdx), %xmm6           # x2[j .. j+1]
        addpd   %xmm4, %xmm6            # x2[j] + A[i*n+j]*y_2[i]
        movupd  %xmm6, (%rdx)           # store back
        add     $16, %r9
        add     $16, %rcx
        add     $16, %rdx
        dec     %r10
        jnz     .Linner_loop

        # ---- scalar tail loop: leftover 0..3 elements ------------------------
.Ltail:
        test    %r11, %r11
        jz      .Lreduce
.Ltail_loop:
        movsd   (%r9), %xmm4            # A[i*n+j]
        movsd   (%rcx), %xmm5           # y_1[j]
        mulsd   %xmm4, %xmm5            # xmm5 = y_1[j] * A       (raw A kept in xmm4)
        addsd   %xmm5, %xmm3            # accumulate scalar partial
        mulsd   %xmm0, %xmm4            # xmm4 = A[i*n+j] * y_2[i]
        addsd   (%rdx), %xmm4           # x2[j] + product
        movsd   %xmm4, (%rdx)           # store back
        add     $8, %r9
        add     $8, %rcx
        add     $8, %rdx
        dec     %r11
        jnz     .Ltail_loop

        # ---- row epilogue: reduce accumulator, finish x1[i] ------------------
.Lreduce:
        movapd  %xmm1, %xmm4
        unpckhpd %xmm1, %xmm4           # xmm4 = {high lane, high lane}
        addsd   %xmm4, %xmm1            # low lane = sum of the two partial lanes
        addsd   %xmm3, %xmm1            # add scalar tail partial
        addsd   (%rsi), %xmm1           # add original x1[i]
        movsd   %xmm1, (%rsi)           # store x1[i]
        add     $8, %rsi

        inc     %rax
        cmp     %rdi, %rax
        jb      .Louter

        ret
        .size   mvt, .-mvt
