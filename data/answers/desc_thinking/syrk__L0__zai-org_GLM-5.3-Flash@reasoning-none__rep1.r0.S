# ================================================================================
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   C (n x n), A (n x m), row-major.  For every i in [0,n) and every j <= i:
#       C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
#   Entries of C with j > i are left untouched.
#
# Strategy, row by row (row i of C):
#   - j is processed in blocks of 4 rows.  For each block, 4 accumulators (one
#     per j) accumulate vector-over-k dot products; A row i and A rows
#     j0..j0+3 are both read unit-stride (one moving pointer plus constant
#     byte displacements from row i to rows j0..j0+3).
#   - the remaining (<= 3) j's are handled one row at a time.
#   - each result finishes as  C = beta*C + alpha * (vecdot + scalar_tail).
#
# System V AMD64 ABI.  GNU as, AT&T syntax.  No calls, no AVX-512.
# ================================================================================

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vmovapd %xmm0, %xmm14           # alpha
        vmovapd %xmm1, %xmm15           # beta

        mov     %rdi, %r8               # n
        mov     %rsi, %r9               # m
        mov     %rdx, %r13              # C
        mov     %rcx, %r12              # A

        xor     %r10d, %r10d            # i = 0
.Lrow:
        # rbx = C + i*n  (first element of row i of C)
        mov     %r10, %rax
        imul    %r8, %rax
        lea     (%r13,%rax,8), %rbx
        xor     %edi, %edi              # j0 = 0 (start of current j block)

.Lblock:                                # ---------- full 4-j blocks ----------
        mov     %r10, %rax
        sub     $3, %rax                # i - 3
        cmp     %rax, %rdi
        jg      .Lsingle                # need j0+3 <= i for a full block

        # byte displacement of A row (j0+jp) relative to A row i:
        #   d_jp = ((j0+jp) - i) * m * 8     (negative for rows above i)
        mov     %rdi, %rax
        sub     %r10, %rax              # j0 - i
        imul    %r9, %rax
        shl     $3, %rax
        mov     %rax, %r11              # d0
        mov     %r9, %rcx
        shl     $3, %rcx                # m*8  (one row stride in bytes)
        lea     (%r11,%rcx,1), %r14     # d1
        lea     (%r14,%rcx,1), %r15     # d2
        lea     (%r15,%rcx,1), %rsi     # d3

        # rbp = A + i*m   (row i of A, k = 0)
        mov     %r10, %rax
        imul    %r9, %rax
        shl     $3, %rax
        lea     (%r12,%rax,1), %rbp

        mov     %r9, %rdx
        shr     $2, %rdx                # number of 4-wide k chunks
        vxorpd  %ymm0, %ymm0, %ymm0     # acc(j0)   = 0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc(j0+1) = 0
        vxorpd  %ymm2, %ymm2, %ymm2     # acc(j0+2) = 0
        vxorpd  %ymm3, %ymm3, %ymm3     # acc(j0+3) = 0
        test    %rdx, %rdx
        jz      .Lb_nok4
        .p2align 4
.Lb_k4:                                 # acc_jp += A[i][k..k+3]*A[j0+jp][k..k+3]
        vmovupd (%rbp), %ymm4
        vmovupd (%rbp,%r11), %ymm5
        vfmadd231pd %ymm4, %ymm5, %ymm0
        vmovupd (%rbp,%r14), %ymm6
        vfmadd231pd %ymm4, %ymm6, %ymm1
        vmovupd (%rbp,%r15), %ymm7
        vfmadd231pd %ymm4, %ymm7, %ymm2
        vmovupd (%rbp,%rsi), %ymm8
        vfmadd231pd %ymm4, %ymm8, %ymm3
        add     $32, %rbp
        sub     $1, %rdx
        jnz     .Lb_k4
.Lb_nok4:
        # scalar tail over the last (m & 3) values of k
        vxorpd  %xmm10, %xmm10, %xmm10
        vxorpd  %xmm11, %xmm11, %xmm11
        vxorpd  %xmm12, %xmm12, %xmm12
        vxorpd  %xmm13, %xmm13, %xmm13
        mov     %r9, %rcx
        and     $3, %rcx
        jz      .Lb_fin
.Lb_k1:
        vmovsd  (%rbp), %xmm9
        vfmadd231sd (%rbp,%r11), %xmm9, %xmm10
        vfmadd231sd (%rbp,%r14), %xmm9, %xmm11
        vfmadd231sd (%rbp,%r15), %xmm9, %xmm12
        vfmadd231sd (%rbp,%rsi), %xmm9, %xmm13
        add     $8, %rbp
        sub     $1, %rcx
        jnz     .Lb_k1
.Lb_fin:
        lea     (%rbx,%rdi,8), %rax     # &C[i*n + j0]

        # horizontal reductions ->  t_jp = alpha * dot(j0+jp)
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vaddsd  %xmm10, %xmm0, %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0

        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm5, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm11, %xmm1, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1

        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vaddsd  %xmm12, %xmm2, %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vaddsd  %xmm13, %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3

        # C[j0..j0+3] = C[j0..j0+3]*beta + t
        vunpcklpd %xmm1, %xmm0, %xmm9   # [t0, t1]
        vunpcklpd %xmm3, %xmm2, %xmm4   # [t2, t3]
        vinsertf128 $1, %xmm4, %ymm9, %ymm9
        vbroadcastsd %xmm15, %ymm6      # beta in all lanes
        vmovupd (%rax), %ymm7
        vfmadd231pd %ymm7, %ymm6, %ymm9
        vmovupd %ymm9, (%rax)

        add     $4, %rdi
        jmp     .Lblock

.Lsingle:                               # ---------- remaining j's, one at a time ----------
.Lsingle_loop:
        cmp     %r10, %rdi
        jg      .Lnext_i                # j > i -> row i complete

        mov     %rdi, %rax
        sub     %r10, %rax              # j - i
        imul    %r9, %rax
        shl     $3, %rax
        mov     %rax, %r11              # d = (j - i)*m*8
        mov     %r10, %rax
        imul    %r9, %rax
        shl     $3, %rax
        lea     (%r12,%rax,1), %rbp     # rbp = A + i*m  (row i, k = 0)

        mov     %r9, %rdx
        shr     $2, %rdx
        vxorpd  %ymm0, %ymm0, %ymm0
        test    %rdx, %rdx
        jz      .Ls_nok4
        .p2align 4
.Ls_k4:
        vmovupd (%rbp), %ymm4
        vmovupd (%rbp,%r11), %ymm5
        vfmadd231pd %ymm4, %ymm5, %ymm0
        add     $32, %rbp
        sub     $1, %rdx
        jnz     .Ls_k4
.Ls_nok4:
        vxorpd  %xmm10, %xmm10, %xmm10
        mov     %r9, %rcx
        and     $3, %rcx
        jz      .Ls_fin
.Ls_k1:
        vmovsd  (%rbp), %xmm9
        vfmadd231sd (%rbp,%r11), %xmm9, %xmm10
        add     $8, %rbp
        sub     $1, %rcx
        jnz     .Ls_k1
.Ls_fin:
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vaddsd  %xmm10, %xmm0, %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0    # alpha * dot(A_i, A_j)
        vmovsd  (%rbx,%rdi,8), %xmm5
        vfmadd231sd %xmm5, %xmm15, %xmm0  # C*beta + alpha*dot
        vmovsd  %xmm0, (%rbx,%rdi,8)

        add     $1, %rdi
        jmp     .Lsingle_loop

.Lnext_i:
        add     $1, %r10
        cmp     %r8, %r10
        jl      .Lrow

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
.size syrk, .-syrk
