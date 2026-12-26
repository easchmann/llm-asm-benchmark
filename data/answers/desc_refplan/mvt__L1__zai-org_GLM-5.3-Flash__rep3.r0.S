# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j]   * y_1[j]
# x2[i] += sum_j A[j*n+i]   * y_2[j]
#
# GNU as, AT&T syntax, System V AMD64.
# Avoids AVX-512.
#
# Register usage:
#   rdi = n                (also row stride in doubles for scaling)
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = current row pointer of A (advances by 8*n bytes per row)
#   r10 = i (row index)
#   r11 = j (column index)
#   rax = n & -4 (vectorizable column count)
#   ymm2 = dot-product accumulator for x1 (4 lanes)
#   ymm3 = y_2[i] broadcast to 4 lanes
#   ymm4, ymm5 = temporaries
#   ymm6 = accumulated x2 vector contributions over all rows
#
# x2's vector part is accumulated across all rows in ymm6 and added to
# the initial x2 values once at the end; the scalar tail of x2 is
# updated row by row with load/add/store, as is x1.

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        # rax = n & -4
        mov     rax, rdi
        and     rax, -4

        # ymm6 = 0 : accumulates sum_i A[i][j]*y_2[i] for j in [0, rax)
        vxorpd  ymm6, ymm6, ymm6

        # i = 0
        xor     r10, r10

.Lrow_loop:
        # ymm2 = 0 : dot product accumulator for row i
        vxorpd  ymm2, ymm2, ymm2

        # ymm3 = broadcast of y_2[i]
        vbroadcastsd ymm3, qword ptr [r8 + r10*8]

        # j = 0
        xor     r11, r11

.Lvec_loop:
        cmp     r11, rax
        jae     .Lscalar_loop

        # ymm4 = A[i][j..j+3]
        vmovupd ymm4, [r9 + r11*8]

        # accumulate A[i][j..j+3] * y_1[j..j+3] into ymm2
        vmulpd  ymm5, ymm4, [rcx + r11*8]
        vaddpd  ymm2, ymm2, ymm5

        # accumulate A[i][j..j+3] * y_2[i] into the x2 accumulator
        vmulpd  ymm5, ymm4, ymm3
        vaddpd  ymm6, ymm6, ymm5

        add     r11, 4
        jmp     .Lvec_loop

.Lscalar_loop:
        cmp     r11, rdi
        jae     .Lreduce

        # a = A[i][j]
        vmovsd  xmm4, qword ptr [r9 + r11*8]

        # sum += A[i][j] * y_1[j]
        vmulsd  xmm5, xmm4, qword ptr [rcx + r11*8]
        vaddsd  xmm2, xmm2, xmm5

        # x2[j] += A[i][j] * y_2[i]
        vmulsd  xmm5, xmm4, xmm3
        vaddsd  xmm5, xmm5, qword ptr [rdx + r11*8]
        vmovsd  qword ptr [rdx + r11*8], xmm5

        inc     r11
        jmp     .Lscalar_loop

.Lreduce:
        # horizontal sum of the 4 lanes of ymm2
        vextractf128 xmm4, ymm2, 1
        vaddpd  xmm2, xmm2, xmm4
        vhaddpd xmm2, xmm2, xmm2
        vhaddpd xmm2, xmm2, xmm2        # lane 0 = total sum

        # x1[i] += sum
        vaddsd  xmm2, xmm2, qword ptr [rsi + r10*8]
        vmovsd  qword ptr [rsi + r10*8], xmm2

        # advance row pointer by 8*n bytes
        lea     r9, [r9 + rdi*8]

        inc     r10
        cmp     r10, rdi
        jb      .Lrow_loop

        # add the accumulated vector contributions to x2's initial values
        xor     r11, r11
.Lx2_store:
        cmp     r11, rax
        jae     .Ldone
        vmovupd ymm4, [rdx + r11*8]
        vaddpd  ymm4, ymm4, ymm6
        vmovupd [rdx + r11*8], ymm4
        add     r11, 4
        jmp     .Lx2_store

.Ldone:
        vzeroupper
        ret
        .size   mvt, . - mvt
