#
# syrk --  C := beta*C + alpha * A * A^T   for the lower triangle of C
#          (every entry with i >= j, diagonal included).  Entries of C
#          above the diagonal are left completely untouched.
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   C : n x n, row major     C[i][j] at C[i*n + j]
#   A : n x m, row major     A[i][k] at A[i*m + k]
#   C and A do not overlap, n >= 1, m >= 1.
#
# For every j <= i it computes
#     C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# i.e. a dot product of row i of A with row j of A.
#
# System V AMD64 ABI:
#     %rdi = n   %rsi = m   %xmm0 = alpha   %xmm1 = beta   %rdx = C   %rcx = A
#
# GNU assembler, AT&T syntax, x86-64 Linux.
# Uses AVX (VEX encoded 128/256-bit instructions only, no AVX-512, no FMA).

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp

        # keep the arguments in registers that survive the whole routine
        mov     %rdi, %r8               # r8  = n
        mov     %rsi, %r9               # r9  = m
        mov     %rdx, %r10              # r10 = C
        mov     %rcx, %r11              # r11 = A
        # %xmm0 = alpha and %xmm1 = beta stay live for the entire function

        # trip counts of the vector kernel (they only depend on m)
        mov     %r9, %r15
        shr     $4, %r15                # r15 = m/16          4x4-vector blocks
        mov     %r9, %rbx
        and     $15, %rbx
        shr     $2, %rbx                # rbx = (m%16)/4      single 4-vectors
        mov     %r9, %rbp
        and     $3, %rbp                # rbp = m%4           scalar leftovers

        xor     %edi, %edi              # i = 0   (row of C / row of A)

.Li_loop:
        cmp     %r8, %rdi               # while (i < n)
        jge     .Ldone

        # r12 = A + i*m        (row i of A)
        mov     %r9, %rax
        imul    %rdi, %rax
        lea     (%r11,%rax,8), %r12
        # r13 = C + i*n        (row i of C, column walk pointer)
        mov     %r8, %rax
        imul    %rdi, %rax
        lea     (%r10,%rax,8), %r13

        mov     %r11, %r14              # r14 = row j of A, starts at row 0
        xor     %esi, %esi              # j = 0

.Lj_loop:
        cmp     %rdi, %rsi              # only j <= i is written,
        jg      .Lj_end                 # columns above the diagonal untouched

        mov     %r12, %rax              # rax walks row i of A
        mov     %r14, %rcx              # rcx walks row j of A

        cmp     $8, %r9                 # small m -> scalar dot is cheaper
        jge     .Ldot_vec

        # ----------------------------------------------------------------
        #  scalar dot product,   m < 8   (2 independent accumulators)
        # ----------------------------------------------------------------
        vxorpd  %xmm2, %xmm2, %xmm2     # acc for even k
        vxorpd  %xmm3, %xmm3, %xmm3     # acc for odd  k
        mov     %r9, %rdx
        shr     $1, %rdx                # m/2 pairs
        je      .Lsc_odd
        .p2align 4
.Lsc_k2:
        vmovsd    (%rax), %xmm6
        vmulsd    (%rcx), %xmm6, %xmm6
        vaddsd    %xmm6, %xmm2, %xmm2
        vmovsd    8(%rax), %xmm7
        vmulsd    8(%rcx), %xmm7, %xmm7
        vaddsd    %xmm7, %xmm3, %xmm3
        add     $16, %rax
        add     $16, %rcx
        dec     %rdx
        jne     .Lsc_k2
        vaddsd  %xmm3, %xmm2, %xmm2     # merge the two accumulators
.Lsc_odd:
        testq   $1, %r9                 # odd m -> one leftover element
        je      .Ldot_done
        vmovsd    (%rax), %xmm6
        vmulsd    (%rcx), %xmm6, %xmm6
        vaddsd    %xmm6, %xmm2, %xmm2
        jmp     .Ldot_done

        # ----------------------------------------------------------------
        #  AVX dot product,  m >= 8 : blocks of 16, then 4, then scalars,
        #  4 accumulators keep the add chains apart.
        # ----------------------------------------------------------------
        .p2align 4
.Ldot_vec:
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5

        mov     %r15, %rdx              # blocks of 16 doubles
        test    %rdx, %rdx
        je      .Lrem4
.Lk16:
        vmovupd   (%rcx), %ymm6
        vmulpd    (%rax), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm2, %ymm2
        vmovupd   32(%rcx), %ymm7
        vmulpd    32(%rax), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm3, %ymm3
        vmovupd   64(%rcx), %ymm6
        vmulpd    64(%rax), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm4, %ymm4
        vmovupd   96(%rcx), %ymm7
        vmulpd    96(%rax), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm5, %ymm5
        add     $128, %rax
        add     $128, %rcx
        dec     %rdx
        jne     .Lk16

.Lrem4:
        mov     %rbx, %rdx              # remaining 4-double vectors
        test    %rdx, %rdx
        je      .Lhadd
.Lk4:
        vmovupd   (%rcx), %ymm6
        vmulpd    (%rax), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm2, %ymm2
        add     $32, %rax
        add     $32, %rcx
        dec     %rdx
        jne     .Lk4

.Lhadd:                                 # fold the 4 accumulators -> xmm2[63:0]
        vaddpd    %ymm3, %ymm2, %ymm2
        vaddpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd    %xmm3, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm3
        vaddsd    %xmm3, %xmm2, %xmm2

.Lvtail:
        mov     %rbp, %rdx              # m%4 leftover scalars
        test    %rdx, %rdx
        je      .Ldot_done
.Lk1:
        vmovsd    (%rax), %xmm6
        vmulsd    (%rcx), %xmm6, %xmm6
        vaddsd    %xmm6, %xmm2, %xmm2
        add     $8, %rax
        add     $8, %rcx
        dec     %rdx
        jne     .Lk1

        # ----------------------------------------------------------------
        #  C[i][j] = beta*C[i][j] + alpha*dot      (dot in xmm2[63:0])
        # ----------------------------------------------------------------
.Ldot_done:
        vmovsd    (%r13), %xmm4          # C[i][j]
        vmulsd    %xmm1, %xmm4, %xmm4    # * beta
        vmulsd    %xmm0, %xmm2, %xmm2    # alpha * dot
        vaddsd    %xmm2, %xmm4, %xmm4
        vmovsd    %xmm4, (%r13)

        add     $8, %r13                # next column of row i of C
        lea     (%r14,%r9,8), %r14      # row j+1 of A
        inc     %rsi                    # ++j
        jmp     .Lj_loop

.Lj_end:
        inc     %rdi                    # ++i
        jmp     .Li_loop

.Ldone:
        vzeroupper
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
