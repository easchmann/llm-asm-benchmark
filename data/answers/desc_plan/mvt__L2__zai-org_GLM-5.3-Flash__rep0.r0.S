# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Computes:
#   x1[i] += sum_j A[i*n+j] * y_1[j]        (x1 = x1 + A*y_1)
#   x2[j] += A[i*n+j] * y_2[i]              (x2 = x2 + A^T*y_2)
# GNU as, AT&T syntax, x86-64 System V. Uses AVX (256-bit) only; no AVX-512, no FMA3.
#
# Register usage after entry:
#   rdi = n (constant)
#   rsi = walking pointer for x1 (advances 8 bytes per row)
#   rdx = walking pointer for x2 (advances 8*n bytes per row, resets implicitly)
#   rcx = walking pointer for y_1 (same walk pattern as rdx/r9)
#   r8  = walking pointer for y_2 (advances 8 bytes per row)
#   r9  = walking pointer into A (row stride is exactly 8*n bytes)
#   rax = outer loop counter (row index i)
#   r10 = inner vector-loop counter (n >> 2)
#   r11 = scalar tail counter (n & 3)
#
# Floating point:
#   xmm0 = y_2[i] scalar for the current row
#   ymm7 = broadcast of y_2[i]
#   ymm1 = vector dot-product accumulator for the current row (x1 part)
#   xmm3 = scalar accumulator for the tail part of the row dot product
#   xmm1 = final row dot result after horizontal reduction

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        # args: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
        xor     rax, rax                # row index i = 0

.Louter:
        # r10 = n >> 2 : number of full 4-double blocks in this row
        mov     r10, rdi
        shr     r10, 2
        # r11 = n & 3 : number of leftover elements in this row
        mov     r11, rdi
        and     r11, 3

        # xmm0 = y_2[i]; advance y_2 pointer
        vmovsd  xmm0, [r8]
        add     r8, 8
        vbroadcastsd ymm7, xmm0         # ymm7 = {y_2[i], y_2[i], y_2[i], y_2[i]}

        # zero accumulators for this row
        vxorpd  ymm1, ymm1, ymm1        # vector partial sum of A[i,*]*y_1
        vxorpd  xmm3, xmm3, xmm3        # scalar partial for the tail elements

        # ---- inner vector loop: j in steps of 4 ------------------------------
        test    r10, r10
        jz      .Ltail
.Linner_loop:
        vmovupd ymm4, [r9]              # A[i*n+j .. j+3]
        vmovupd ymm5, [rcx]             # y_1[j .. j+3]
        vmulpd  ymm5, ymm5, ymm4        # A*y_1 products
        vaddpd  ymm1, ymm1, ymm5        # accumulate dot product
        vmulpd  ymm5, ymm5, ymm7        # A*y_2[i] products (reuse temp)
        vmovupd ymm6, [rdx]             # x2[j .. j+3]
        vaddpd  ymm6, ymm6, ymm5        # x2[j] + A[i*n+j]*y_2[i]
        vmovupd [rdx], ymm6             # store back
        add     r9, 32
        add     rcx, 32
        add     rdx, 32
        dec     r10
        jnz     .Linner_loop

        # ---- scalar tail loop: leftover 0..3 elements ------------------------
.Ltail:
        test    r11, r11
        jz      .Lreduce
.Ltail_loop:
        vmovsd  xmm4, [r9]              # A[i*n+j]
        vmovsd  xmm5, [rcx]             # y_1[j]
        vmulsd  xmm5, xmm5, xmm4       # A*y_1 product
        vaddsd  xmm3, xmm3, xmm5        # accumulate scalar partial
        vmulsd  xmm5, xmm4, xmm0        # A[i*n+j]*y_2[i]
        vaddsd  xmm5, xmm5, [rdx]       # x2[j] + product
        vmovsd  [rdx], xmm5             # store back
        add     r9, 8
        add     rcx, 8
        add     rdx, 8
        dec     r11
        jnz     .Ltail_loop

        # ---- row epilogue: reduce ymm1, finish x1[i] -------------------------
.Lreduce:
        vextractf128 xmm4, ymm1, 1      # high 128 bits of vector partial
        vaddpd  xmm1, xmm1, xmm4        # sum the two 2-lane partials
        vunpckhpd xmm4, xmm1, xmm1     # xmm4 = high lane of xmm1
        vaddsd  xmm1, xmm1, xmm4        # sum the two lanes -> row dot (vector part)
        vaddsd  xmm1, xmm1, xmm3        # add scalar tail partial
        vaddsd  xmm1, xmm1, [rsi]       # add original x1[i]
        vmovsd  [rsi], xmm1             # store x1[i]
        add     rsi, 8

        inc     rax
        cmp     rax, rdi
        jb      .Louter

        vzeroupper
        ret
        .size   mvt, .-mvt
