# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Computes:
#   x1[i] += sum_j A[i*n+j] * y_1[j]        (x1 = x1 + A*y_1)
#   x2[j] += A[i*n+j] * y_2[i]              (x2 = x2 + A^T*y_2)
# GNU as, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (256-bit); no AVX-512, no FMA3.
#
# Register usage after entry:
#   %rdi = n (constant)
#   %rsi = walking pointer for x1 (advances 8 bytes per row)
#   %rdx = walking pointer for x2 (advances 8*n bytes per row, resets implicitly)
#   %rcx = walking pointer for y_1 (same walk pattern as %rdx/%r9)
#   %r8  = walking pointer for y_2 (advances 8 bytes per row)
#   %r9  = walking pointer into A (row stride is exactly 8*n bytes)
#   %rax = outer loop counter (row index i)
#   %r10 = inner vector-loop counter (n >> 2)
#   %r11 = scalar tail counter (n & 3)
#
# Floating point:
#   %xmm0 = y_2[i] scalar for the current row
#   %ymm7 = broadcast of y_2[i]
#   %ymm1 = vector dot-product accumulator for the current row
#   %xmm3 = scalar accumulator for the tail part of the row dot product
#   %xmm1 = final row dot result after horizontal reduction

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        # args: %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
        xor     %rax, %rax              # row index i = 0

.Louter:
        # %r10 = n >> 2 : number of full 4-double blocks in this row
        mov     %rdi, %r10
        shr     $2, %r10
        # %r11 = n & 3 : number of leftover elements in this row
        mov     %rdi, %r11
        and     $3, %r11

        # %xmm0 = y_2[i]; advance y_2 pointer
        vmovsd  (%r8), %xmm0
        add     $8, %r8
        vbroadcastsd %xmm0, %ymm7       # ymm7 = {y_2[i], y_2[i], y_2[i], y_2[i]}

        # zero accumulators for this row
        vxorpd  %ymm1, %ymm1, %ymm1     # vector partial sum of A[i,*]*y_1
        vxorpd  %xmm3, %xmm3, %xmm3     # scalar partial for the tail elements

        # ---- inner vector loop: j in steps of 4 ------------------------------
        test    %r10, %r10
        jz      .Ltail
.Linner_loop:
        vmovupd (%r9), %ymm4            # A[i*n+j .. j+3]
        vmovupd (%rcx), %ymm5           # y_1[j .. j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # A*y_1 products          (ymm5 = ymm5*ymm4)
        vaddpd  %ymm5, %ymm1, %ymm1     # accumulate dot product  (ymm1 += ymm5)
        vmulpd  %ymm7, %ymm5, %ymm5     # A*y_2[i] products       (ymm5 = ymm5*ymm7)
        vmovupd (%rdx), %ymm6           # x2[j .. j+3]
        vaddpd  %ymm5, %ymm6, %ymm6     # x2[j] + A[i*n+j]*y_2[i]
        vmovupd %ymm6, (%rdx)           # store back
        add     $32, %r9
        add     $32, %rcx
        add     $32, %rdx
        dec     %r10
        jnz     .Linner_loop

        # ---- scalar tail loop: leftover 0..3 elements ------------------------
.Ltail:
        test    %r11, %r11
        jz      .Lreduce
.Ltail_loop:
        vmovsd  (%r9), %xmm4            # A[i*n+j]
        vmovsd  (%rcx), %xmm5           # y_1[j]
        vmulsd  %xmm4, %xmm5, %xmm5     # A*y_1 product           (xmm5 = xmm5*xmm4)
        vaddsd  %xmm5, %xmm3, %xmm3     # accumulate scalar partial
        vmulsd  %xmm0, %xmm4, %xmm5     # A[i*n+j]*y_2[i]         (xmm5 = xmm4*xmm0)
        vaddsd  (%rdx), %xmm5, %xmm5    # x2[j] + product
        vmovsd  %xmm5, (%rdx)           # store back
        add     $8, %r9
        add     $8, %rcx
        add     $8, %rdx
        dec     %r11
        jnz     .Ltail_loop

        # ---- row epilogue: reduce ymm1, finish x1[i] -------------------------
.Lreduce:
        vextractf128 $1, %ymm1, %xmm4   # high 128 bits of vector partial
        vaddpd  %xmm4, %xmm1, %xmm1     # sum the two 2-lane partials
        vunpckhpd %xmm1, %xmm1, %xmm4   # xmm4 = high lane of xmm1
        vaddsd  %xmm4, %xmm1, %xmm1     # sum the two lanes -> row dot (vector part)
        vaddsd  %xmm3, %xmm1, %xmm1     # add scalar tail partial
        vaddsd  (%rsi), %xmm1, %xmm1    # add original x1[i]
        vmovsd  %xmm1, (%rsi)           # store x1[i]
        add     $8, %rsi

        inc     %rax
        cmp     %rdi, %rax
        jb      .Louter

        vzeroupper
        ret
        .size   mvt, .-mvt
