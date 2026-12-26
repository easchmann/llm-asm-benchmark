# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i][j] * y_1[j]      (row dot products, vectorized over j)
# x2[i] += sum_j A[j][i] * y_2[j]      (computed as x2 += A^T * y_2: for every
#                                       column panel, x2_panel += A_row *
#                                       y_2[j] accumulated over all rows j,
#                                       so A is read sequentially and the x2
#                                       panel stays in registers per panel)
#
# System V AMD64 calling convention:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register map:
#   r12 = n (preserved)      ebx = 8*n (row stride, preserved)
#   r13 = x2 (preserved)     r14 = A (preserved)      r15 = y_2 (preserved)
#
# Only AVX/AVX2 instructions are used (no FMA, no AVX-512).

        .text
        .p2align 4
        .globl mvt
        .type mvt, @function
mvt:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r13              # r13 = x2
        movq    %r8,  %r15              # r15 = y_2
        movq    %rcx, %r8               # r8  = y_1
        movq    %r9,  %r14              # r14 = A
        movq    %rdi, %r12              # r12 = n

        testq   %r12, %r12
        je      .Lmvt_done

        movq    %r12, %rbx
        shlq    $3, %rbx                # rbx = 8*n = row stride of A in bytes

############################ part 1: x1[i] += row dot ############################
        movq    %r14, %r9               # r9 = pointer to current A row base
        movq    %r12, %r11
        andq    $3, %r11                # r11 = n & 3 (scalar tail length)
        movq    %r12, %rdi              # rdi = number of rows left

.Lx1_row:
        vpxor   %ymm0, %ymm0, %ymm0     # four independent accumulators
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm8, %xmm8, %xmm8     # accumulator for scalar tail

        movq    %r12, %rcx
        shrq    $2, %rcx                # rcx = number of 4-double chunks
        movq    %rcx, %r10
        shrq    $2, %rcx                # rcx = groups of 4 chunks (16 doubles)
        andq    $3, %r10                # r10 = leftover chunks

        movq    %r9,  %rax              # rax walks the A row
        movq    %r8,  %rdx              # rdx walks y_1

        testq   %rcx, %rcx
        je      .Lx1_chunks
        .p2align 4
.Lx1_group:
        vmovupd  0(%rax), %ymm4
        vmulpd   0(%rdx), %ymm4, %ymm6
        vaddpd   %ymm6, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm4
        vmulpd  32(%rdx), %ymm4, %ymm6
        vaddpd   %ymm6, %ymm1, %ymm1
        vmovupd 64(%rax), %ymm4
        vmulpd  64(%rdx), %ymm4, %ymm6
        vaddpd   %ymm6, %ymm2, %ymm2
        vmovupd 96(%rax), %ymm4
        vmulpd  96(%rdx), %ymm4, %ymm6
        vaddpd   %ymm6, %ymm3, %ymm3
        addq     $128, %rax
        addq     $128, %rdx
        decq     %rcx
        jne      .Lx1_group

.Lx1_chunks:
        testq   %r10, %r10
        je      .Lx1_scalar
.Lx1_chunk:
        vmovupd (%rax), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r10
        jne     .Lx1_chunk

.Lx1_scalar:
        movq    %r11, %rcx
        testq   %rcx, %rcx
        je      .Lx1_combine
.Lx1_elem:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jne     .Lx1_elem

.Lx1_combine:
        # merge the four vector chains, then horizontal sum across lanes
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vhaddpd         %xmm0, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0     # fold in scalar tail
        vaddsd  (%rsi), %xmm0, %xmm0    # += x1[i]
        vmovsd  %xmm0, (%rsi)           # store x1[i]

        addq    $8, %rsi                # next x1 element
        addq    %rbx, %r9               # next A row
        decq    %rdi
        jne     .Lx1_row

############################ part 2: x2[i] += column dot ############################
        # x2[i] += sum_j A[j][i] * y_2[j], blocked over columns of x2 in
        # 16-double panels held in ymm0..ymm3 while the whole column of A
        # is swept row by row.
        movq    %r14, %r9               # r9 = current A panel base (row 0)
        movq    %r12, %rcx
        shrq    $4, %rcx                # rcx = number of full 16-column panels
        testq   %rcx, %rcx
        je      .Lx2_vectail
        .p2align 4
.Lx2_panel:
        vmovupd 0(%r13), %ymm0          # x2 panel -> registers (accumulate on top of it)
        vmovupd 32(%r13), %ymm1
        vmovupd 64(%r13), %ymm2
        vmovupd 96(%r13), %ymm3
        movq    %r9,  %rax              # walk A rows for this panel
        movq    %r15, %rdx              # walk y_2
        movq    %r12, %r10              # rows left
        .p2align 4
.Lx2_jrow:
        vbroadcastsd (%rdx), %ymm4      # y_2[j] in all lanes
        vmulpd  0(%rax), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmulpd  32(%rax), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  64(%rax), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  96(%rax), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    %rbx, %rax
        addq    $8, %rdx
        decq    %r10
        jne     .Lx2_jrow
        vmovupd %ymm0, 0(%r13)
        vmovupd %ymm1, 32(%r13)
        vmovupd %ymm2, 64(%r13)
        vmovupd %ymm3, 96(%r13)
        addq    $128, %r13              # next x2 panel
        addq    $128, %r9               # next A panel offset
        decq    %rcx
        jne     .Lx2_panel

.Lx2_vectail:
        movq    %r12, %rcx
        andq    $15, %rcx               # leftover columns (< 16)
        movq    %rcx, %rdi
        andq    $3, %rdi                # scalar leftover count
        shrq    $2, %rcx                # leftover full 4-double vectors
        testq   %rcx, %rcx
        je      .Lx2_scalar
        .p2align 4
.Lx2_vpanel:
        vmovupd (%r13), %ymm0           # load existing x2 block: we must ADD
        movq    %r9,  %rax
        movq    %r15, %rdx
        movq    %r12, %r10
.Lx2_vjrow:
        vbroadcastsd (%rdx), %ymm4
        vmulpd  (%rax), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0     # acc += A[j][c..c+3] * y_2[j]
        addq    %rbx, %rax
        addq    $8, %rdx
        decq    %r10
        jne     .Lx2_vjrow
        vmovupd %ymm0, (%r13)           # x2[c..c+3] += accumulated sum
        addq    $32, %r13
        addq    $32, %r9
        decq    %rcx
        jne     .Lx2_vpanel

.Lx2_scalar:
        testq   %rdi, %rdi
        je      .Lmvt_done
        movq    %r13, %r8               # fixed base of remaining x2 columns
        movq    %r15, %rdx              # walk y_2
        movq    %r12, %r10              # rows left
        .p2align 4
.Lx2_srow:
        movq    %r8,  %r11              # restart x2 walker at column base
        movq    %r9,  %rax              # A row at remaining column offset
        vmovsd  (%rdx), %xmm4           # y_2[j]
        movq    %rdi, %rcx              # remaining column count
.Lx2_scol:
        vmovsd  (%rax), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm5     # y_2[j] * A[j][c+k]
        vaddsd  (%r11), %xmm5, %xmm5    # + x2[c+k]
        vmovsd  %xmm5, (%r11)
        addq    $8, %rax
        addq    $8, %r11
        decq    %rcx
        jne     .Lx2_scol
        addq    %rbx, %r9               # next A row
        addq    $8, %rdx                # next y_2 element
        decq    %r10
        jne     .Lx2_srow

.Lmvt_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size mvt, .-mvt
