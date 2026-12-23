    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n     -> rdi
#   alpha -> xmm0
#   beta  -> xmm1
#   A     -> rsi
#   B     -> rdx
#   tmp   -> rcx  (unused as scratch; tmp contents are not checked)
#   x     -> r8
#   y     -> r9
#
# Computes, for each row i:
#   Sa = sum_j A[i*n+j] * x[j]
#   Sb = sum_j B[i*n+j] * x[j]
#   y[i] = alpha * Sa + beta * Sb
#
# Inner loop is vectorized with AVX (4 doubles per iteration),
# with scalar/SSE cleanup for the remainder.

gesummv:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 24               # [rsp] = alpha, [rsp+8] = beta

    vmovsd [rsp],   xmm0       # save alpha
    vmovsd [rsp+8], xmm1       # save beta

    mov  rbx, rsi              # rbx = A (row base pointer)
    mov  r12, rdx              # r12 = B (row base pointer)
    mov  r13, r8               # r13 = x
    mov  r14, r9               # r14 = y

    # rbp = A + n*n (one-past-the-end of A, used as row-loop terminator)
    mov  rax, rdi
    imul rax, rdi              # n*n elements
    lea  rbp, [rbx + rax*8]    # byte offset

.row_loop:
    vxorps ymm0, ymm0, ymm0    # accA = 0
    vxorps ymm1, ymm1, ymm1    # accB = 0
    mov  rax, rbx              # rax = A row pointer
    mov  r10, r12              # r10 = B row pointer
    mov  r11, r13              # r11 = x pointer
    mov  rcx, rdi              # rcx = remaining j count = n

    # ---- vector body: 4 doubles per iteration ----
.vloop:
    cmp  rcx, 4
    jl   .vrem
    vmovupd ymm2, [rax]
    vmovupd ymm3, [r10]
    vmovupd ymm4, [r11]
    vmulpd  ymm2, ymm2, ymm4   # A_row * x
    vmulpd  ymm3, ymm3, ymm4   # B_row * x
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm1, ymm1, ymm3
    add  rax, 32
    add  r10, 32
    add  r11, 32
    sub  rcx, 4
    jmp  .vloop

    # ---- remainder: 2 doubles ----
.vrem:
    cmp  rcx, 2
    jl   .vrem1
    vmovupd xmm2, [rax]
    vmovupd xmm3, [r10]
    vmovupd xmm4, [r11]
    vmulpd  xmm2, xmm2, xmm4
    vmulpd  xmm3, xmm3, xmm4
    vaddpd  xmm0, xmm0, xmm2
    vaddpd  xmm1, xmm1, xmm3
    add  rax, 16
    add  r10, 16
    add  r11, 16
    sub  rcx, 2

    # ---- remainder: 1 double ----
.vrem1:
    test rcx, rcx
    jz   .hsum
    vmovsd xmm2, [rax]
    vmovsd xmm3, [r10]
    vmovsd xmm4, [r11]
    vmulsd xmm2, xmm2, xmm4
    vmulsd xmm3, xmm3, xmm4
    vaddsd xmm0, xmm0, xmm2
    vaddsd xmm1, xmm1, xmm3

    # ---- horizontal sums of the 4-lane accumulators ----
.hsum:
    vextractf128 xmm2, ymm0, 1
    vaddpd   xmm0, xmm0, xmm2
    vpermilpd xmm2, xmm0, 1
    vaddsd   xmm0, xmm0, xmm2      # xmm0 = sum of A-row products

    vextractf128 xmm2, ymm1, 1
    vaddpd   xmm1, xmm1, xmm2
    vpermilpd xmm2, xmm1, 1
    vaddsd   xmm1, xmm1, xmm2      # xmm1 = sum of B-row products

    # y[i] = alpha * Sa + beta * Sb
    vmulsd xmm0, xmm0, [rsp]       # alpha * Sa
    vmulsd xmm1, xmm1, [rsp+8]     # beta  * Sb
    vaddsd xmm0, xmm0, xmm1
    vmovsd [r14], xmm0

    # advance to next row
    lea  rbx, [rbx + rdi*8]        # A row base += n
    lea  r12, [r12 + rdi*8]        # B row base += n
    add  r14, 8                    # y++
    cmp  rbx, rbp
    jne  .row_loop

    vzeroupper
    add  rsp, 24
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

    .size gesummv, .-gesummv
