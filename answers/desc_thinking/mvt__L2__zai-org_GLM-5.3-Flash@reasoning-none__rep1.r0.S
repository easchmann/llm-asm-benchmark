/* call-id: 104079 */

#---------------------------------------------------------------------
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j]*y_1[j]      (x1 += A*y_1)
# x2[j] += sum_i A[i*n+j]*y_2[i]      (x2 += A^T*y_2)
#
# One pass over A, row by row.  For every row i:
#   1) vector dot product of the row with y_1, added to x1[i]
#   2) the row scaled by y_2[i] is added (read-modify-write) to x2
# 256-bit AVX ops (4 doubles/vector); the (n & 3) trailing elements
# of each row are handled with one masked (vmaskmovpd) 256-bit
# load/store set, so no out-of-bounds access ever occurs.
# Only SSE2/AVX encodings are used (no AVX-512, no FMA); leaf function.
#---------------------------------------------------------------------

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        # args: %rdi=n  %rsi=x1  %rdx=x2  %rcx=y_1  %r8=y_2  %r9=A
        sub     $40, %rsp

        mov     %rdi, %rax
        shl     $3, %rax
        mov     %rax, 24(%rsp)          # [24] row stride in bytes = 8*n
        mov     %rdi, %rax
        shr     $2, %rax
        mov     %rax, 8(%rsp)           # [8]  full 256-bit chunks per row
        mov     %rdi, %rax
        and     $3, %rax
        mov     %rax, 16(%rsp)          # [16] tail elements (0..3)
        mov     %rdx, (%rsp)            # [0]  x2 base
        mov     %rcx, 32(%rsp)          # [32] y_1 base
        mov     %r9,  %r10              # r10 -> current row of A
        mov     %rdi, %r9               # r9  = rows remaining

        mov     16(%rsp), %rax
        shl     $5, %rax
        lea     .Lmvt_mask(%rip), %rdx
        vmovdqu (%rdx,%rax), %ymm7      # ymm7 = tail mask for n&3 elements

        .p2align 4
.Lrow:
        #---------------- x1[i] += dot(A_row, y_1) ----------------
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        mov     32(%rsp), %rax          # rax -> y_1
        mov     8(%rsp), %rcx           # rcx = chunk count for this row
        mov     %rcx, %rdx
        shr     $2, %rdx                # groups of 4 chunks
        je      .Ldot_gdone
.Ldot_groups:
        vmovupd (%r10), %ymm4
        vmulpd  (%rax), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%r10), %ymm4
        vmulpd  32(%rax), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%r10), %ymm4
        vmulpd  64(%rax), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%r10), %ymm4
        vmulpd  96(%rax), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        add     $128, %r10
        add     $128, %rax
        dec     %rdx
        jne     .Ldot_groups
.Ldot_gdone:
        and     $3, %rcx                # leftover full chunks (0..3)
        je      .Ldot_mdone
.Ldot_mid:
        vmovupd (%r10), %ymm4
        vmulpd  (%rax), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        add     $32, %r10
        add     $32, %rax
        dec     %rcx
        jne     .Ldot_mid
.Ldot_mdone:
        vmaskmovpd (%r10), %ymm7, %ymm4  # A row tail (masked lanes -> 0)
        vmaskmovpd (%rax), %ymm7, %ymm5  # y_1 tail (masked lanes -> 0)
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        # reduce ymm0..ymm3 to one scalar
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0     # + x1[i]
        vmovsd  %xmm0, (%rsi)            # x1[i] = x1[i] + dot
        add     $8, %rsi                 # -> x1[i+1]

        #---------------- x2 += A_row * y_2[i] ----------------
        vbroadcastsd (%r8), %ymm4        # y_2[i]
        mov     8(%rsp), %rcx
        shl     $5, %rcx
        sub     %rcx, %r10               # r10 -> start of this row again
        mov     (%rsp), %r11             # r11 -> x2
        mov     8(%rsp), %rcx
        mov     %rcx, %rdx
        shr     $2, %rdx
        je      .Lx2_gdone
.Lx2_groups:
        vmulpd  (%r10), %ymm4, %ymm5
        vaddpd  (%r11), %ymm5, %ymm5
        vmovupd %ymm5, (%r11)
        vmulpd  32(%r10), %ymm4, %ymm6
        vaddpd  32(%r11), %ymm6, %ymm6
        vmovupd %ymm6, 32(%r11)
        vmulpd  64(%r10), %ymm4, %ymm5
        vaddpd  64(%r11), %ymm5, %ymm5
        vmovupd %ymm5, 64(%r11)
        vmulpd  96(%r10), %ymm4, %ymm6
        vaddpd  96(%r11), %ymm6, %ymm6
        vmovupd %ymm6, 96(%r11)
        add     $128, %r10
        add     $128, %r11
        dec     %rdx
        jne     .Lx2_groups
.Lx2_gdone:
        and     $3, %rcx
        je      .Lx2_mdone
.Lx2_mid:
        vmulpd  (%r10), %ymm4, %ymm5
        vaddpd  (%r11), %ymm5, %ymm5
        vmovupd %ymm5, (%r11)
        add     $32, %r10
        add     $32, %r11
        dec     %rcx
        jne     .Lx2_mid
.Lx2_mdone:
        vmaskmovpd (%r10), %ymm7, %ymm5  # A row tail (masked lanes -> 0)
        vmulpd  %ymm4, %ymm5, %ymm5      # * y_2[i]
        vmaskmovpd (%r11), %ymm7, %ymm6  # x2 tail (read)
        vaddpd  %ymm5, %ymm6, %ymm6
        vmaskmovpd %ymm6, %ymm7, (%r11)  # x2 tail (masked write-back)

        mov     16(%rsp), %rcx
        shl     $3, %rcx
        add     %rcx, %r10               # skip tail bytes -> next row start
        add     $8, %r8                  # -> y_2[i+1]
        dec     %r9
        jne     .Lrow

        vzeroupper
        add     $40, %rsp
        ret
        .size   mvt, .-mvt

        .section .rodata
        .p2align 5
.Lmvt_mask:
        .quad   0, 0, 0, 0                                      # n%4 == 0
        .quad   -1, 0, 0, 0                                     # n%4 == 1
        .quad   -1, -1, 0, 0                                    # n%4 == 2
        .quad   -1, -1, -1, 0                                   # n%4 == 3
