# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 register mapping on entry:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#   r8=tmp, r9=A, stack: B, C, D
#
# Loop order is i-k-j (phase 1) and i-k-j (phase 2). For every element the
# additions happen in the same order as in the reference C code, so results
# are bit-identical (no FMA is used).

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Stack arguments (6 pushes = 48 bytes, plus return address = 8):
        # B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
        mov     56(%rsp), %r10          # r10 = B
        mov     64(%rsp), %r11          # r11 = C
        mov     72(%rsp), %rbx          # rbx = D

        sub     $32, %rsp
        mov     %rdi, 0(%rsp)           # ni
        mov     %rsi, 8(%rsp)           # nj
        mov     %rdx, 16(%rsp)          # nk
        mov     %rcx, 24(%rsp)          # nl

        # ---------------- Phase 1: tmp = alpha * A * B ----------------
        xor     %r12, %r12              # i = 0
.Lp1_i:
        cmp     0(%rsp), %r12           # i < ni ?
        jge     .Lp2_start

        mov     %r12, %r15
        imul    8(%rsp), %r15           # r15 = i*nj
        lea     (%r8,%r15,8), %rdi      # rdi = &tmp[i*nj]

        mov     %r12, %rbp
        imul    16(%rsp), %rbp          # rbp = i*nk

        # zero tmp row i
        xor     %r14, %r14
.Lp1_zero:
        cmp     8(%rsp), %r14
        jge     .Lp1_zero_end
        movq    $0, (%rdi,%r14,8)
        inc     %r14
        jmp     .Lp1_zero
.Lp1_zero_end:

        xor     %r13, %r13              # k = 0
.Lp1_k:
        cmp     16(%rsp), %r13          # k < nk ?
        jge     .Lp1_k_end

        lea     (%rbp,%r13), %rax       # rax = i*nk + k
        movsd   (%r9,%rax,8), %xmm2     # A[i][k]
        mulsd   %xmm0, %xmm2            # xmm2 = alpha * A[i][k]

        mov     %r13, %rax
        imul    8(%rsp), %rax           # rax = k*nj
        lea     (%r10,%rax,8), %rsi     # rsi = &B[k][0]

        xor     %r14, %r14              # j = 0
.Lp1_j:
        cmp     8(%rsp), %r14           # j < nj ?
        jge     .Lp1_j_end
        movsd   (%rsi,%r14,8), %xmm3    # B[k][j]
        mulsd   %xmm2, %xmm3            # (alpha*A[i][k]) * B[k][j]
        movsd   (%rdi,%r14,8), %xmm4    # tmp[i][j]
        addsd   %xmm3, %xmm4
        movsd   %xmm4, (%rdi,%r14,8)
        inc     %r14
        jmp     .Lp1_j
.Lp1_j_end:

        inc     %r13
        jmp     .Lp1_k
.Lp1_k_end:

        inc     %r12
        jmp     .Lp1_i

        # ---------------- Phase 2: D = D * beta + tmp * C ----------------
.Lp2_start:
        xor     %r12, %r12              # i = 0
.Lp2_i:
        cmp     0(%rsp), %r12           # i < ni ?
        jge     .Ldone

        mov     %r12, %r15
        imul    24(%rsp), %r15          # r15 = i*nl
        lea     (%rbx,%r15,8), %rdi     # rdi = &D[i*nl]

        mov     %r12, %rbp
        imul    8(%rsp), %rbp           # rbp = i*nj
        lea     (%r8,%rbp,8), %rsi      # rsi = &tmp[i*nj]

        # D[i][j] *= beta for all j
        xor     %r14, %r14
.Lp2_scale:
        cmp     24(%rsp), %r14          # j < nl ?
        jge     .Lp2_scale_end
        movsd   (%rdi,%r14,8), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, (%rdi,%r14,8)
        inc     %r14
        jmp     .Lp2_scale
.Lp2_scale_end:

        xor     %r13, %r13              # k = 0
.Lp2_k:
        cmp     8(%rsp), %r13           # k < nj ?
        jge     .Lp2_k_end

        movsd   (%rsi,%r13,8), %xmm3    # t = tmp[i][k]

        mov     %r13, %rax
        imul    24(%rsp), %rax          # rax = k*nl
        lea     (%r11,%rax,8), %rdx     # rdx = &C[k][0]

        xor     %r14, %r14              # j = 0
.Lp2_j:
        cmp     24(%rsp), %r14          # j < nl ?
        jge     .Lp2_j_end
        movsd   (%rdx,%r14,8), %xmm4    # C[k][j]
        mulsd   %xmm3, %xmm4            # t * C[k][j]
        movsd   (%rdi,%r14,8), %xmm5    # D[i][j]
        addsd   %xmm4, %xmm5
        movsd   %xmm5, (%rdi,%r14,8)
        inc     %r14
        jmp     .Lp2_j
.Lp2_j_end:

        inc     %r13
        jmp     .Lp2_k
.Lp2_k_end:

        inc     %r12
        jmp     .Lp2_i

.Ldone:
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
