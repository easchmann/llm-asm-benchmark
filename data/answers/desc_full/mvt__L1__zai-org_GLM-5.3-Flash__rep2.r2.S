# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n + j] * y_1[j]     (row pass, contiguous)
# x2[i] += sum_j A[j*n + i] * y_2[j]     (column pass, strided)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit), no AVX-512, no FMA required, no calls.

    .text
    .globl  mvt
    .p2align 4
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # register map
    #   rdi : incoming n
    #   rsi : x1 walking pointer (part 1), then i counter (part 2)
    #   rbp : x2 base
    #   rbx : y_1 base
    #   r12 : y_2 base
    #   r15 : A base
    #   r14 : n (copy)
    #   r13 : n*8 (row stride in bytes)
    #   r9  : walking pointer into A
    #   r10 : y_2 walking pointer / end-of-A pointer (part 1)
    #   rax/rdx/rcx : scratch / counters

    mov     %rdx, %rbp              # x2 base
    mov     %rcx, %rbx              # y_1 base
    mov     %r8,  %r12              # y_2 base
    mov     %r9,  %r15              # A base
    mov     %rdi, %r14              # n
    mov     %rdi, %rax
    shl     $3, %rax
    mov     %rax, %r13              # row stride = n*8

    # ---------------- part 1: rows ----------------
    mov     %r14, %r10
    imul    %r14, %r10              # n*n
    shl     $3, %r10                # n*n*8
    add     %r15, %r10              # one past the last element of A
    mov     %r15, %r9               # A row pointer (start = A)

.Lp1_row:
    cmp     %r10, %r9
    jae     .Lp1_done               # all rows processed

    lea     (%r9, %r13), %rdx       # end of current row

    # full 8-double blocks: block end = row base + (n & ~7)*8
    mov     %r14, %rax
    and     $-8, %rax               # floor to multiple of 8
    shl     $3, %rax
    lea     (%r9, %rax), %rax       # end of vectorized section

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator B (breaks dependency)
    mov     %rbx, %rcx              # y_1 walking pointer

.Lp1_vec:
    cmp     %rax, %r9
    jae     .Lp1_vec_end
    vmovupd (%rcx), %ymm2           # y_1[j..j+7] low half
    vmulpd  (%r9), %ymm2, %ymm4     # A[i][j..j+3] * y_1[j..j+3]
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rcx), %ymm3         # y_1[j+4..j+7]
    vmulpd  32(%r9), %ymm3, %ymm5   # A[i][j+4..j+7] * y_1[j+4..j+7]
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $64, %rcx
    add     $64, %r9
    jmp     .Lp1_vec

.Lp1_vec_end:
    vxorpd  %xmm6, %xmm6, %xmm6     # scalar tail accumulator
.Lp1_tail:
    cmp     %rdx, %r9
    jae     .Lp1_tail_end
    vmovsd  (%rcx), %xmm3           # y_1[j]
    vmulsd  (%r9), %xmm3, %xmm3     # * A[i][j]
    vaddsd  %xmm3, %xmm6, %xmm6
    add     $8, %rcx
    add     $8, %r9
    jmp     .Lp1_tail
.Lp1_tail_end:
    vaddpd  %ymm1, %ymm0, %ymm0     # combine accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # pairwise sum of 128-bit halves
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal total in lane 0
    vaddsd  %xmm6, %xmm0, %xmm0     # add tail sum
    vaddsd  (%rsi), %xmm0, %xmm0    # add x1[i]
    vmovsd  %xmm0, (%rsi)           # store x1[i]
    add     $8, %rsi
    jmp     .Lp1_row

.Lp1_done:

    # ---------------- part 2: columns ----------------
    xor     %esi, %esi              # i = 0

.Lp2_i:
    cmp     %r14, %rsi
    jae     .Lp2_done

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm6, %xmm6, %xmm6     # scalar tail accumulator
    lea     (%r15, %rsi, 8), %r9    # &A[0][i]
    mov     %r12, %r10              # y_2 walking pointer
    mov     %r14, %rcx              # j = n remaining
    lea     (%r13, %r13, 2), %rax   # 3 * row stride (for 3x-stride access)

.Lp2_vec:
    cmp     $4, %rcx
    jb      .Lp2_vec_end
    # gather column values A[j..j+3][i] (strided by n) into lanes
    vmovsd  (%r9), %xmm4            # A[j][i]
    vmovsd  (%r9, %r13), %xmm5      # A[j+1][i]
    vunpcklpd %xmm5, %xmm4, %xmm4   # {A[j][i], A[j+1][i]}
    vmovsd  (%r9, %r13, 2), %xmm5   # A[j+2][i]
    vmovsd  (%r9, %rax), %xmm7      # A[j+3][i]
    vunpcklpd %xmm7, %xmm5, %xmm5   # {A[j+2][i], A[j+3][i]}
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    vmovupd (%r10), %ymm5           # y_2[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r10
    lea     (%r9, %r13, 4), %r9     # advance 4 rows down the column
    sub     $4, %rcx
    jmp     .Lp2_vec

.Lp2_vec_end:
.Lp2_tail:
    test    %rcx, %rcx
    jz      .Lp2_tail_end
    vmovsd  (%r9), %xmm4            # A[j][i]
    vmulsd  (%r10), %xmm4, %xmm4    # * y_2[j]
    vaddsd  %xmm4, %xmm6, %xmm6
    add     $8, %r10
    add     %r13, %r9
    dec     %rcx
    jmp     .Lp2_tail

.Lp2_tail_end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # pairwise sum of 128-bit halves
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal total in lane 0
    vaddsd  %xmm6, %xmm0, %xmm0     # add tail sum
    vaddsd  (%rbp, %rsi, 8), %xmm0, %xmm0   # add x2[i]
    vmovsd  %xmm0, (%rbp, %rsi, 8)  # store x2[i]
    inc     %rsi
    jmp     .Lp2_i

.Lp2_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .note.GNU-stack,"",@progbits
