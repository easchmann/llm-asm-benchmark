# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64: n   -> rdi
#                 alpha -> xmm0
#                 beta  -> xmm1
#                 A   -> rsi
#                 B   -> rdx
#                 tmp -> rcx
#                 x   -> r8
#                 y   -> r9
#
# Only caller-saved registers are used.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    # rax = n & -4  -> number of columns handled by the vector loop
    mov    rax, rdi
    and    rax, -4

    xor    r10d, r10d              # r10 = i = 0

.Lrow_loop:
    vxorpd ymm2, ymm2, ymm2        # accumulator for A row * x
    vxorpd ymm3, ymm3, ymm3        # accumulator for B row * x
    xor    r11d, r11d              # r11 = j = 0

.Lvec_loop:
    cmp    r11, rax
    jae    .Lvec_done
    vmovupd ymm4, [r8 + 8*r11]     # x[j..j+3]
    vmulpd  ymm5, ymm4, [rsi + 8*r11]
    vaddpd  ymm2, ymm2, ymm5       # accA += A[i][j..j+3] * x[j..j+3]
    vmulpd  ymm5, ymm4, [rdx + 8*r11]
    vaddpd  ymm3, ymm3, ymm5       # accB += B[i][j..j+3] * x[j..j+3]
    add    r11, 4
    jmp    .Lvec_loop

.Lvec_done:
    # Reduce 4 lanes -> 2 -> 1 (sum in lane 0)
    vhaddpd ymm2, ymm2, ymm2, 0x01
    vhaddpd ymm2, ymm2, ymm2, 0x01
    vhaddpd ymm3, ymm3, ymm3, 0x01
    vhaddpd ymm3, ymm3, ymm3, 0x01

.Ltail_loop:
    cmp    r11, rdi                # j < n ?
    jae    .Ltail_done
    vmovsd xmm4, [r8 + 8*r11]      # x[j]
    vmulsd xmm5, xmm4, [rsi + 8*r11]
    vaddsd xmm2, xmm2, xmm5        # accA += A[i][j] * x[j]
    vmulsd xmm5, xmm4, [rdx + 8*r11]
    vaddsd xmm3, xmm3, xmm5        # accB += B[i][j] * x[j]
    add    r11, 1
    jmp    .Ltail_loop

.Ltail_done:
    vmulsd xmm4, xmm0, xmm2        # alpha * tmp[i]
    vmulsd xmm5, xmm1, xmm3        # beta  * (sum of B row * x)
    vaddsd xmm4, xmm4, xmm5        # y[i] = alpha*tmp[i] + beta*AccB

    vmovsd [rcx], xmm2             # tmp[i] = AccA
    vmovsd [r9],  xmm4             # y[i]

    # Advance row pointers by one row (8*n bytes)
    lea    rsi, [rsi + rdi*8]
    lea    rdx, [rdx + rdi*8]
    add    rcx, 8
    add    r9,  8

    add    r10, 1
    cmp    r10, rdi
    jb     .Lrow_loop

    vzeroupper
    ret
    .size gesummv, .-gesummv
