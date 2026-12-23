        .text
        .globl gesummv
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# System V: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx, x=r8, y=r9
gesummv:
        mov     rax, rdi
        and     rax, -4              # rax = n & ~3 (number of vector columns)
        xor     r10, r10             # r10 = i = 0
.Lrow:
        cmp     r10, rdi
        jge     .Ldone
        vxorps  ymm2, ymm2, ymm2     # A-sum accumulator (ymm2)
        vxorps  ymm3, ymm3, ymm3     # B-sum accumulator (ymm3)
        xor     r11, r11             # r11 = j = 0
.Lvec:
        cmp     r11, rax
        jge     .Lreduce
        vmovupd ymm4, [r8  + r11*8]  # x[j..j+3]
        vmovupd ymm5, [rsi + r11*8]  # A[i][j..j+3]
        vmulpd  ymm5, ymm5, ymm4
        vaddpd  ymm2, ymm2, ymm5
        vmovupd ymm5, [rdx + r11*8]  # B[i][j..j+3]
        vmulpd  ymm5, ymm5, ymm4
        vaddpd  ymm3, ymm3, ymm5
        add     r11, 4
        jmp     .Lvec
.Lreduce:
        # horizontal sum of accumulator lanes
        vextractf128 xmm4, ymm2, 1
        vaddpd  xmm2, xmm2, xmm4
        vmovhlps xmm5, xmm5, xmm2
        vaddsd  xmm2, xmm2, xmm5
        vextractf128 xmm4, ymm3, 1
        vaddpd  xmm3, xmm3, xmm4
        vmovhlps xmm5, xmm5, xmm3
        vaddsd  xmm3, xmm3, xmm5
        # scalar tail for columns rax..n-1
.Lsca:
        cmp     r11, rdi
        jge     .Lstore
        vmovsd  xmm4, [r8  + r11*8]  # x[j]
        vmovsd  xmm5, [rsi + r11*8]  # A[i][j]
        vmulsd  xmm5, xmm5, xmm4
        vaddsd  xmm2, xmm2, xmm5
        vmovsd  xmm5, [rdx + r11*8]  # B[i][j]
        vmulsd  xmm5, xmm5, xmm4
        vaddsd  xmm3, xmm3, xmm5
        add     r11, 1
        jmp     .Lsca
.Lstore:
        vmovsd  [rcx + r10*8], xmm2  # tmp[i] = A-sum
        vmulsd  xmm5, xmm0, xmm2     # alpha * A-sum
        vmulsd  xmm6, xmm1, xmm3     # beta  * B-sum
        vaddsd  xmm5, xmm5, xmm6
        vmovsd  [r9 + r10*8], xmm5   # y[i]
        lea     rsi, [rsi + rdi*8]   # advance A row pointer by 8*n bytes
        lea     rdx, [rdx + rdi*8]   # advance B row pointer by 8*n bytes
        add     r10, 1               # i++
        jmp     .Lrow
.Ldone:
        vzeroupper
        ret
