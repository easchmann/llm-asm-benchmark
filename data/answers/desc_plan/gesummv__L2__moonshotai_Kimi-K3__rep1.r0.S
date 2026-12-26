# gesummv: y = alpha*A*x + beta*B*x
#
# System V AMD64 arguments:
#   rdi  = n          (long, n >= 1)
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A          (const double *, row-major n x n)
#   rdx  = B          (const double *, row-major n x n)
#   rcx  = tmp        (double *, scratch, length n)
#   r8   = x          (const double *, length n)
#   r9   = y          (double *, output, length n)
#
# Register use:
#   rdi = n (outer bound)            r11 = 8*n (row stride / tail limit)
#   rsi = current row of A           rbx = 8*(n & ~3) (vector limit)
#   rdx = current row of B           r10 = byte offset k within a row
#   rcx = tmp base                   r8  = x base
#   r9  = y base                     rax = i (row index)
#   xmm0/xmm1 = alpha/beta (never written, so preserved across the function)
#   ymm2/ymm3 = accumulators for dot(A row, x) / dot(B row, x)
#   ymm4 = x vector loads            ymm5 = product scratch
#   xmm6/xmm7 = horizontal reduction scratch

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx                    # save only callee-saved register we use

    leaq    (,%rdi,8), %r11         # r11 = rowbytes = 8*n
    movq    %r11, %rbx
    andq    $-32, %rbx              # rbx = vecLimit = 8*(n rounded down to mult of 4)
    xorl    %eax, %eax              # i = 0

.Lrow:
    # per-row accumulators
    vxorpd  %ymm2, %ymm2, %ymm2     # dotA accumulator (4 lanes)
    vxorpd  %ymm3, %ymm3, %ymm3     # dotB accumulator (4 lanes)
    xorl    %r10d, %r10d            # k = 0

    # ---- vector loop: 4 doubles per iteration, trip count = n>>2 ----
    jmp     .LvecTest
.LvecLoop:
    vmovupd (%r8,%r10), %ymm4       # x[k/8 .. k/8+3]
    vmulpd  (%rsi,%r10), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # dotA += A[i][j..j+3] * x[j..j+3]
    vmulpd  (%rdx,%r10), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3     # dotB += B[i][j..j+3] * x[j..j+3]
    addq    $32, %r10
.LvecTest:
    cmpq    %rbx, %r10
    jl      .LvecLoop

    # ---- horizontal reductions (before the scalar tail) ----
    vextractf128 $1, %ymm2, %xmm6   # xmm6 = high 128 bits of dotA acc
    vaddpd  %xmm6, %xmm2, %xmm2     # lane0 += lane2, lane1 += lane3
    vunpckhpd %xmm2, %xmm2, %xmm6   # xmm6 low = lane1
    vaddsd  %xmm6, %xmm2, %xmm2     # xmm2 low = full dotA sum

    vextractf128 $1, %ymm3, %xmm7   # same for dotB
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    # ---- scalar tail: trip count = n & 3 (0..3) ----
    jmp     .LtailTest
.LtailLoop:
    vmovsd  (%r8,%r10), %xmm4       # x[j]
    vmulsd  (%rsi,%r10), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # dotA += A[i][j]*x[j]
    vmulsd  (%rdx,%r10), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # dotB += B[i][j]*x[j]
    addq    $8, %r10
.LtailTest:
    cmpq    %r11, %r10
    jl      .LtailLoop

    # ---- stores: tmp[i] = dotA; y[i] = alpha*dotA + beta*dotB ----
    vmovsd  %xmm2, (%rcx,%rax,8)    # tmp[i] = dotA (before scaling)
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dotA
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * dotB
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)     # y[i] = result

    # ---- advance to next row ----
    addq    %r11, %rsi              # A row pointer += 8*n
    addq    %r11, %rdx              # B row pointer += 8*n
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow

    vzeroupper                      # avoid AVX/SSE transition penalty in caller
    popq    %rbx
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
