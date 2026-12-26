# ---------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Computes: y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
#
#   phase 1: tmp[i] = dot(A row i, x)
#   phase 2: y[i]   = alpha*tmp[i] + beta*dot(B row i, x)
#
# System V register map on entry:
#   n     -> rdi      alpha -> xmm0
#   A     -> rsi      beta  -> xmm1
#   B     -> rdx
#   tmp   -> rcx
#   x     -> r8
#   y     -> r9
# ---------------------------------------------------------------------------
        .text
        .globl  gesummv
        .p2align 4
gesummv:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp               # scratch: alpha at 0(%rsp), beta at 8(%rsp)

        mov     %rdi, %rbx              # rbx = n
        mov     %rsi, %r12              # r12 = A (base, for row-walking init)
        mov     %rdx, %r13              # r13 = B (base, for phase 2)
        mov     %rcx, %r14              # r14 = tmp base
        mov     %r8,  %r15              # r15 = x
        mov     %r9,  %rbp              # rbp = walking y pointer
        vmovsd  %xmm0, (%rsp)           # save alpha
        vmovsd  %xmm1, 8(%rsp)          # save beta
        lea     0(,%rbx,8), %r10        # r10 = 8*n : row stride in bytes

# ===================== Phase 1: tmp[i] = dot(A row i, x) =================
        mov     %r12, %rsi              # rsi = walking row pointer (A)
        mov     %r14, %rdx              # rdx = walking tmp pointer
        xor     %edi, %edi              # rdi = row index i
.Lp1_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0 (reset for every row)
        vxorpd  %ymm3, %ymm3, %ymm3     # acc1 = 0 (independent accumulator)
        xor     %ecx, %ecx              # rcx = byte offset within row
        mov     %r10, %r9
        and     $-64, %r9               # bytes covered by the 64-byte loop
.Lp1_vec8:
        cmp     %r9, %rcx
        jae     .Lp1_v4
        vmovupd (%rsi,%rcx), %ymm1      # A[i][j .. j+3]
        vmovupd (%r15,%rcx), %ymm2      # x[j .. j+3]
        vfmadd231pd %ymm2, %ymm1, %ymm0 # acc0 += row * x
        vmovupd 32(%rsi,%rcx), %ymm1    # A[i][j+4 .. j+7]
        vmovupd 32(%r15,%rcx), %ymm2    # x[j+4 .. j+7]
        vfmadd231pd %ymm2, %ymm1, %ymm3 # acc1 += row*x
        add     $64, %rcx
        jmp     .Lp1_vec8
.Lp1_v4:
        mov     %r10, %r9
        and     $-32, %r9               # bytes covered by the 32-byte loop
.Lp1_v4l:
        cmp     %r9, %rcx
        jae     .Lp1_scal
        vmovupd (%rsi,%rcx), %ymm1
        vmovupd (%r15,%rcx), %ymm2
        vfmadd231pd %ymm2, %ymm1, %ymm0
        add     $32, %rcx
        jmp     .Lp1_v4l
.Lp1_scal:
        cmp     %r10, %rcx
        jae     .Lp1_hsum
        vmovsd  (%rsi,%rcx), %xmm1      # A[i][j]
        vmovsd  (%r15,%rcx), %xmm2      # x[j]
        vfmadd231sd %xmm2, %xmm1, %xmm0 # adds into lane 0, total unchanged
        add     $8, %rcx
        jmp     .Lp1_scal
.Lp1_hsum:
        vaddpd  %ymm3, %ymm0, %ymm0     # elementwise: [a0,b0,c0,d0]+[a1,b1,c1,d1]
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]  (upper half)
        vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
        vpermilpd $1, %xmm1, %xmm2      # xmm2 = [b+d, a+c]
        vaddsd  %xmm1, %xmm2, %xmm2     # xmm2.l0 = (a+c) + (b+d) = full sum
        vmovsd  %xmm2, (%rdx)           # tmp[i] = dot(A row i, x)
        add     $8, %rdx
        add     %r10, %rsi              # advance to next row of A
        inc     %rdi
        cmp     %rbx, %rdi
        jb      .Lp1_row

# ============ Phase 2: y[i] = alpha*tmp[i] + beta*dot(B row i, x) =========
        vmovsd  (%rsp), %xmm4           # xmm4 = alpha
        vmovsd  8(%rsp), %xmm5          # xmm5 = beta
        mov     %r13, %rsi              # rsi = walking row pointer (B)
        mov     %r14, %rdx              # rdx = restart walking tmp at index 0
        xor     %edi, %edi              # rdi = row index i
.Lp2_row:
        vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0 (reset for every row)
        vxorpd  %ymm3, %ymm3, %ymm3     # acc1 = 0
        xor     %ecx, %ecx
        mov     %r10, %r9
        and     $-64, %r9
.Lp2_vec8:
        cmp     %r9, %rcx
        jae     .Lp2_v4
        vmovupd (%rsi,%rcx), %ymm1
        vmovupd (%r15,%rcx), %ymm2
        vfmadd231pd %ymm2, %ymm1, %ymm0
        vmovupd 32(%rsi,%rcx), %ymm1
        vmovupd 32(%r15,%rcx), %ymm2
        vfmadd231pd %ymm2, %ymm1, %ymm3
        add     $64, %rcx
        jmp     .Lp2_vec8
.Lp2_v4:
        mov     %r10, %r9
        and     $-32, %r9
.Lp2_v4l:
        cmp     %r9, %rcx
        jae     .Lp2_scal
        vmovupd (%rsi,%rcx), %ymm1
        vmovupd (%r15,%rcx), %ymm2
        vfmadd231pd %ymm2, %ymm1, %ymm0
        add     $32, %rcx
        jmp     .Lp2_v4l
.Lp2_scal:
        cmp     %r10, %rcx
        jae     .Lp2_hsum
        vmovsd  (%rsi,%rcx), %xmm1
        vmovsd  (%r15,%rcx), %xmm2
        vfmadd231sd %xmm2, %xmm1, %xmm0
        add     $8, %rcx
        jmp     .Lp2_scal
.Lp2_hsum:
        vaddpd  %ymm3, %ymm0, %ymm0     # merge the two accumulators
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
        vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
        vpermilpd $1, %xmm1, %xmm2      # xmm2 = [b+d, a+c]
        vaddsd  %xmm1, %xmm2, %xmm2     # xmm2.l0 = full dot product
        vmovsd  (%rdx), %xmm0           # xmm0 = tmp[i]
        vmulsd  %xmm4, %xmm0, %xmm0     # xmm0 = alpha * tmp[i]
        vfmadd231sd %xmm2, %xmm5, %xmm0 # xmm0 += beta * dot
        vmovsd  %xmm0, (%rbp)           # y[i] = result
        add     $8, %rdx
        add     $8, %rbp
        add     %r10, %rsi              # advance to next row of B
        inc     %rdi
        cmp     %rbx, %rdi
        jb      .Lp2_row

        vzeroupper
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
