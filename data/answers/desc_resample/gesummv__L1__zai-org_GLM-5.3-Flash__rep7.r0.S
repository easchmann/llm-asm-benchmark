# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Per row i:
#   tmp[i] = sum_j A[i][j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r13, rdi                 # r13 = n
    mov     rbx, r13
    shl     rbx, 3                   # rbx = n * 8 (row stride in bytes)
    vmovapd xmm14, xmm0              # xmm14 = alpha
    vmovapd xmm15, xmm1              # xmm15 = beta
    xor     r12d, r12d               # i = 0

.row_loop:
    cmp     r12, r13
    jge     .done
    mov     rax, r12
    imul    rax, rbx                 # row byte offset = i * n * 8
    lea     r10, [rsi + rax]         # r10 = &A[i][0]
    lea     r11, [rdx + rax]         # r11 = &B[i][0]

    # ---- vectorized part: 4 doubles at a time ----
    vxorpd  ymm0, ymm0, ymm0         # accumulator for A row
    vxorpd  ymm1, ymm1, ymm1         # accumulator for B row
    xor     r14d, r14d               # j = 0
    mov     r15, r13
    and     r15, -4                  # r15 = (n / 4) * 4

.vloop:
    cmp     r14, r15
    jge     .reduce
    vmovupd ymm2, [r8 + r14*8]           # x[j .. j+3]
    vmulpd  ymm4, ymm2, [r10 + r14*8]    # A[i][j..j+3] * x[j..j+3]
    vmulpd  ymm5, ymm2, [r11 + r14*8]    # B[i][j..j+3] * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm4
    vaddpd  ymm1, ymm1, ymm5
    add     r14, 4
    jmp     .vloop

.reduce:
    # horizontal reduction of ymm0 -> xmm0 (sum over A row)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd   %xmm0, %xmm0, %xmm2
    vunpckhpd %xmm2, %xmm0, %xmm0
    vaddsd   %xmm0, %xmm0, %xmm2         # xmm0 = sum of A row * x

    # horizontal reduction of ymm1 -> xmm1 (sum over B row)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd   %xmm1, %xmm1, %xmm2
    vunpckhpd %xmm2, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm1, %xmm2         # xmm1 = sum of B row * x

    # ---- scalar tail: remaining j (n % 4 elements) ----
.tail_loop:
    cmp     r14, r13
    jge     .combine
    vmovsd  xmm3, [r8 + r14*8]           # x[j]
    vmulsd  xmm3, xmm3, [r10 + r14*8]    # A[i][j] * x[j]
    vaddsd  xmm0, xmm0, xmm3
    vmulsd  xmm3, xmm3, [r11 + r14*8]    # B[i][j] * x[j]
    vaddsd  xmm1, xmm1, xmm3
    inc     r14
    jmp     .tail_loop

.combine:
    vmovsd  [rcx + r12*8], xmm0          # tmp[i] = sumA
    vmulsd  xmm0, xmm0, xmm14            # alpha * tmp[i]
    vmulsd  xmm1, xmm1, xmm15            # beta  * sumB
    vaddsd  xmm0, xmm0, xmm1             # y[i] = alpha*tmp[i] + beta*sumB
    vmovsd  [r9 + r12*8], xmm0           # store y[i]

    inc     r12
    jmp     .row_loop

.done:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
    .size gesummv, . - gesummv
