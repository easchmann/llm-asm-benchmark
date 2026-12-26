# syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C: n x n row-major, A: n x m row-major.
# For j <= i (lower triangle incl. diagonal):
#   C[i][j] = beta*C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k]
# Upper triangle of C is left byte-for-byte unchanged.
#
# System V args: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A.
# GNU assembler, AT&T syntax. AVX only (no FMA, no AVX-512), no calls made.
#
# NOTE: the scalar tail accumulates into a separate register (%xmm6), NOT into
# %ymm3.  A VEX.128 op with an xmm destination zeroes bits 128..255 of the
# destination, so accumulating the tail into %xmm3 would wipe lanes 2 and 3 of
# the vector part before the horizontal reduction could use them.

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx                    # callee-saved
        push    %r12
        push    %r13

        mov     %rcx, %rbx              # %rbx = A base
        mov     %rdx, %r12              # %r12 = C base

        # %r13 = scalar-tail byte limit = m*8
        mov     %rsi, %r13
        shl     $3, %r13

        # %rdx = vector byte limit = (m & ~3)*8   (0 if m < 4)
        mov     %rsi, %rdx
        and     $-4, %rdx
        shl     $3, %rdx

        xor     %r8d, %r8d              # i = 0
        mov     %r12, %r10              # %r10 = C row i base
        mov     %rbx, %r11              # %r11 = A row i base

.Li_loop:                               # ---- outer loop over i ----
        xor     %r9d, %r9d              # j = 0

.Lj_loop:                               # ---- middle loop over j (0..i) ----
        # %rax = A + j*8*m  (row j of A)
        mov     %r9, %rax
        imul    %rsi, %rax
        lea     (%rbx,%rax,8), %rax

        vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator (4 lanes)
        vxorpd  %ymm6, %ymm6, %ymm6     # scalar-tail accumulator (lane 0 only)
        xor     %ecx, %ecx              # byte offset within the rows

.Lvec:                                  # vectorized k loop, 4 doubles/iter
        cmp     %rdx, %rcx
        jae     .Ltail
        vmovupd (%rax,%rcx), %ymm4      # A[j][4t..4t+3]
        vmovupd (%r11,%rcx), %ymm5      # A[i][4t..4t+3]
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        add     $32, %rcx
        jmp     .Lvec

.Ltail:                                 # scalar k loop, 1 double/iter
        cmp     %r13, %rcx              # while rcx < m*8
        jae     .Lreduce
        vmovsd  (%rax,%rcx), %xmm4      # A[j][k]
        vmovsd  (%r11,%rcx), %xmm5      # A[i][k]
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6     # separate accumulator: does not
        add     $8, %rcx                # clobber lanes 1..3 of %ymm3
        jmp     .Ltail

.Lreduce:                               # horizontal sum of %ymm3 -> %xmm3
        vextractf128 $1, %ymm3, %xmm4
        vaddpd   %xmm4, %xmm3, %xmm3    # lane0 = v0+v2, lane1 = v1+v3
        vpermilpd $1, %xmm3, %xmm4      # %xmm4 lane0 = v1+v3
        vaddsd   %xmm4, %xmm3, %xmm3    # %xmm3 = full vector dot product
        vaddsd   %xmm6, %xmm3, %xmm3    # + scalar tail -> complete dot product

        vmulsd  %xmm3, %xmm0, %xmm3     # alpha * dot
        vmovsd  (%r10,%r9,8), %xmm5     # C[i][j]
        vmulsd  %xmm1, %xmm5, %xmm5     # beta * C[i][j]
        vaddsd  %xmm3, %xmm5, %xmm5     # beta*C[i][j] + alpha*dot
        vmovsd  %xmm5, (%r10,%r9,8)     # store (lower triangle only)

        inc     %r9
        cmp     %r8, %r9                # j <= i ?
        jle     .Lj_loop

        # advance row bases: A row stride 8*m bytes, C row stride 8*n bytes
        lea     (%r10,%rdi,8), %r10
        lea     (%r11,%rsi,8), %r11
        inc     %r8
        cmp     %rdi, %r8               # i < n ?
        jl      .Li_loop

        vzeroupper
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   syrk, .-syrk
