# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n(rdi)  alpha(xmm0)  beta(xmm1)  A(rsi)  B(rdx)  tmp(rcx)  x(r8)  y(r9)
#
# Uses only AVX (256-bit), separate multiply and add, AT&T syntax.

    .text
    .p2align 4
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rax = n & -4  (number of columns handled by vector loop)
    mov     rax, rdi
    and     rax, -4
    xor     r10d, r10d              # row index i = 0

.Lrow_loop:
    vpxor   ymm2, ymm2, ymm2        # accumulator for A row * x
    vpxor   ymm3, ymm3, ymm3        # accumulator for B row * x
    xor     r11d, r11d              # column index j = 0

.Lvec_loop:
    cmp     r11, rax
    jae     .Lvec_done
    vmovupd ymm4, [r8 + r11*8]      # x[j..j+3]
    vmulpd  ymm5, ymm4, [rsi + r11*8]
    vaddpd  ymm2, ymm2, ymm5
    vmulpd  ymm5, ymm4, [rdx + r11*8]
    vaddpd  ymm3, ymm3, ymm5
    add     r11, 4
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal reduction of ymm2 (A sum)
    vperm2f128 ymm5, ymm2, ymm2, $0x01
    vaddpd  ymm2, ymm2, ymm5        # l0=l0+l2, l1=l1+l3
    vhaddpd ymm2, ymm2, ymm2, ymm2  # low 64 bits = full sum
    # horizontal reduction of ymm3 (B sum)
    vperm2f128 ymm5, ymm3, ymm3, $0x01
    vaddpd  ymm3, ymm3, ymm5
    vhaddpd ymm3, ymm3, ymm3, ymm3

    # scalar tail for columns >= n & -4
    mov     r11, rax
.Lscal_loop:
    cmp     r11, rdi
    jae     .Lscal_done
    vmovsd  xmm4, [rsi + r11*8]     # A[i][j]
    vmulsd  xmm4, xmm4, [r8 + r11*8]
    vaddsd  ymm2, ymm2, xmm4
    vmovsd  xmm5, [rdx + r11*8]     # B[i][j]
    vmulsd  xmm5, xmm5, [r8 + r11*8]
    vaddsd  ymm3, ymm3, xmm5
    inc     r11
    jmp     .Lscal_loop

.Lscal_done:
    # tmp[i] = A-sum
    vmovsd  [rcx], xmm2
    # y[i] = alpha * A-sum + beta * B-sum
    vmulsd  xmm4, xmm0, xmm2
    vmulsd  xmm5, xmm1, xmm3
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9], xmm4

    # advance row pointers and output pointers
    add     rcx, 8
    add     r9, 8
    lea     rsi, [rsi + rdi*8]
    lea     rdx, [rdx + rdi*8]
    add     r10, 1
    cmp     r10, rdi
    jb      .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv
