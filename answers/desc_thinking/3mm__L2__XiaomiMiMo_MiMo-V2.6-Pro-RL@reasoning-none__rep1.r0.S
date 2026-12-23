        .text
        .globl  mm3
        .type   mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)

mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Save scalar arguments
        movq    %rdi, %rbp          # ni
        movq    %rsi, %rbx          # nj
        movq    %rdx, %r12          # nk
        movq    %rcx, %r13          # nl
        movq    %r8,  %r14          # nm

        # 7th arg E is at 8(%rsp) after 6 pushes
        movq    8(%rsp),  %r15      # E

        # ==============================================================
        # STAGE 1:  F = C * D       (C: nj x nm, D: nm x nl, F: nj x nl)
        # We compute F row by row. For row i, F[i][l] = sum_p C[i][p]*D[p][l].
        # For fixed i and fixed l block of 4, iterate p and accumulate.
        # ==============================================================
        # Register plan (stage 1):
        #   rbp = ni (saved; we can reuse during stage 1)
        #   ... actually we only need nj, nl, nm here, plus bases.

        movq    %rbx, %rax          # i counter = nj
        xorq    %r8, %r8            # i offset in F (byte offset) = 0
sd_row:
        xorq    %r9, %r9            # l block offset (units of 4 doubles) in row
        movq    %r13, %rcx          # blocks counter = nl >> 2
        shrq    $2, %rcx
        jz      sd_tail_setup

sd_blocks:
        # Accumulate 4 sums at l = r9*4 .. +3
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

        movq    %r14, %rdx          # p counter = nm
        # cptr = C + i*nm*8
        leaq    (%r10,%r14,8), %rdi
        imulq   %r15, %rdi          # wait: this is wrong register usage
