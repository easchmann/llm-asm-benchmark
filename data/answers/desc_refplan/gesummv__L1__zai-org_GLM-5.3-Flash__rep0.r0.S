# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx, x=r8, y=r9
#
# For each row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j]*x[j])

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        # r10 = row index i, r11 = column index j, rax = n & -4
        xor     r10d, r10d
.Louter:
        mov     rax, rdi
        and     rax, -4

        vxorpd  ymm2, ymm2, ymm2        # A-row accumulator
        vxorpd  ymm3, ymm3, ymm3        # B-row accumulator
        xor     r11d, r11d

.Lvec:
        cmp     r11, rax
        jae     .Lreduce
        vmovupd ymm4, [r8 + r11*8]      # x[j..j+3]
        vmulpd  ymm5, ymm4, [rsi + r11*8]
        vaddpd  ymm2, ymm2, ymm5
        vmulpd  ymm5, ymm4, [rdx + r11*8]
        vaddpd  ymm3, ymm3, ymm5
        add     r11, 4
        jmp     .Lvec

.Lreduce:
        # horizontal sum of ymm2 -> xmm2
        vextractf128 xmm4, ymm2, 1
        vaddpd  xmm2, xmm2, xmm4
        vmovhlps xmm4, xmm4, xmm2
        vaddsd  xmm2, xmm2, xmm4
        # horizontal sum of ymm3 -> xmm3
        vextractf128 xmm4, ymm3, 1
        vaddpd  xmm3, xmm3, xmm4
        vmovhlps xmm4, xmm4, xmm3
        vaddsd  xmm3, xmm3, xmm4

        # scalar tail: j from rax while j < n
.Ltail:
        cmp     r11, rdi
        jae     .Lstore
        vmovsd  xmm4, [rsi + r11*8]
        vmulsd  xmm4, xmm4, [r8 + r11*8]
        vaddsd  xmm2, xmm2, xmm4
        vmovsd  xmm4, [rdx + r11*8]
        vmulsd  xmm4, xmm4, [r8 + r11*8]
        vaddsd  xmm3, xmm3, xmm4
        inc     r11
        jmp     .Ltail

.Lstore:
        vmovsd  [rcx + r10*8], xmm2     # tmp[i] = A-sum
        vmulsd  xmm4, xmm0, xmm2        # alpha * tmp[i]
        vmulsd  xmm5, xmm1, xmm3        # beta  * B-sum
        vaddsd  xmm4, xmm4, xmm5
        vmovsd  [r9 + r10*8], xmm4      # y[i]

        lea     rsi, [rsi + rdi*8]      # advance A row pointer
        lea     rdx, [rdx + rdi*8]      # advance B row pointer
        inc     r10
        cmp     r10, rdi
        jb      .Louter

        vzeroupper
        ret
        .size   gesummv, .-gesummv
