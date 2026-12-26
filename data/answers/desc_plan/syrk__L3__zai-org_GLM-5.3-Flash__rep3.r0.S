# syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C: n x n row-major, A: n x m row-major.
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i only.
#
# System V args: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A.
# GNU assembler, AT&T syntax. AVX only (no FMA, no AVX-512).

        .text
        .globl syrk
syrk:
        push    rbx                     # callee-saved
        push    r12                     # callee-saved
        push    r13                     # callee-saved

        mov     rbx, rcx                # rbx = A base
        mov     r12, rdx                # r12 = C base

        # r13 = scalar-tail byte limit = m*8
        mov     r13, rsi
        shl     r13, 3

        # rdx = vector byte limit = (m & ~3) * 8   (0 if m < 4)
        mov     rdx, rsi
        and     rdx, -4
        shl     rdx, 3

        xor     r8d, r8d                # i = 0
        mov     r10, r12                # r10 = C row i base
        mov     r11, rbx                # r11 = A row i base

.Li_loop:                               # ---- outer loop over i ----
        xor     r9d, r9d                # j = 0

.Lj_loop:                               # ---- middle loop over j (0..i) ----
        # rax = A + j*8*m  (row j of A)
        mov     rax, r9
        imul    rax, rsi
        lea     rax, [rbx + rax*8]

        vxorpd  ymm3, ymm3, ymm3        # accumulate dot product here
        xor     ecx, ecx                # rcx = byte offset within the rows

.Lvec:                                  # vectorized k loop, 4 doubles/iter
        cmp     rcx, rdx
        jae     .Ltail
        vmovupd ymm4, [rax + rcx]       # A[j][4t..4t+3]
        vmovupd ymm5, [r11 + rcx]       # A[i][4t..4t+3]
        vmulpd  ymm4, ymm4, ymm5
        vaddpd  ymm3, ymm3, ymm4
        add     rcx, 32
        jmp     .Lvec

.Ltail:                                 # scalar k loop, 1 double/iter
        cmp     rcx, r13                # while rcx < m*8
        jae     .Lreduce
        vmovsd  xmm4, [rax + rcx]       # A[j][k]
        vmovsd  xmm5, [r11 + rcx]       # A[i][k]
        vmulsd  xmm4, xmm4, xmm5
        vaddsd  xmm3, xmm3, xmm4        # into lane 0, merged with vector part
        add     rcx, 8
        jmp     .Ltail

.Lreduce:                               # horizontal sum of ymm3 -> lhs xmm3
        vextractf128 xmm4, ymm3, 1
        vaddpd   xmm3, xmm3, xmm4
        vpermilpd xmm4, xmm3, 1
        vaddsd   xmm3, xmm3, xmm4       # xmm3 = dot product

        vmulsd  xmm3, xmm0, xmm3        # alpha * dot
        vmovsd  xmm5, [r10 + r9*8]      # C[i][j]
        vmulsd  xmm5, xmm1, xmm5        # beta * C[i][j]
        vaddsd  xmm5, xmm5, xmm3        # beta*C + alpha*dot
        vmovsd  [r10 + r9*8], xmm5      # store (lower triangle only)

        inc     r9
        cmp     r9, r8                  # j <= i ?
        jle     .Lj_loop

        # advance row bases: A row stride 8*m, C row stride 8*n
        lea     r10, [r10 + rdi*8]
        lea     r11, [r11 + rsi*8]
        inc     r8
        cmp     r8, rdi                 # i < n ?
        jl      .Li_loop

        vzeroupper
        pop     r13
        pop     r12
        pop     rbx
        ret
