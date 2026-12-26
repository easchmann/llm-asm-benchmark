# gesummv.S
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Computes: y = alpha * (A * x) + beta * (B * x)
#
# System V AMD64 calling convention:
#   n     -> rdi
#   alpha -> xmm0
#   beta  -> xmm1
#   A     -> rsi
#   B     -> rdx
#   tmp   -> rcx
#   x     -> r8
#   y     -> r9
#
# GNU assembler, AT&T syntax. Uses only AVX (256-bit) instructions.

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Save callee-saved registers we clobber
    pushq %rbx
    pushq %r12
    pushq %r14

    # Register plan:
    #   r13 = n
    #   r10 = row index i
    #   r11 = element offset of current row start (i * n)
    #   rax = running pointer into A row
    #   r14 = running pointer into B row
    #   r12 = running pointer into x
    #   rbx = remaining column count j
    #   ymm2 / xmm2 = accumulator for A row products
    #   ymm3 / xmm3 = accumulator for B row products
    #   rsi, rdx, r8, r9 = base pointers A, B, x, y (preserved)
    #   xmm0, xmm1 = alpha, beta (preserved)

    movq  %rdi, %r13              # r13 = n
    xorl  %r10d, %r10d            # i = 0
    xorl  %r11d, %r11d            # row element offset = 0

.row_loop:
    vxorps %ymm2, %ymm2, %ymm2    # accA = 0
    vxorps %ymm3, %ymm3, %ymm3    # accB = 0

    leaq  (%rsi,%r11,8), %rax     # &A[i*n]
    leaq  (%rdx,%r11,8), %r14     # &B[i*n]
    movq  %r8,  %r12              # x
    movq  %r13, %rbx              # j = n (remaining columns)

    # ---- vector main loop: 4 doubles per iteration ----
.vector_loop:
    cmpq  $4, %rbx
    jl    .tail_check

    vmovupd (%rax), %ymm4         # A row chunk
    vmovupd (%r12), %ymm5         # x chunk
    vmulpd  %ymm5, %ymm4, %ymm4   # A * x
    vaddpd  %ymm4, %ymm2, %ymm2   # accA += A*x

    vmovupd (%r14), %ymm6         # B row chunk
    vmulpd  %ymm5, %ymm6, %ymm6   # B * x
    vaddpd  %ymm6, %ymm3, %ymm3   # accB += B*x

    addq  $32, %rax
    addq  $32, %r14
    addq  $32, %r12
    subq  $4,  %rbx
    jmp   .vector_loop

    # ---- scalar tail: 0..3 remaining columns ----
.tail_check:
    testq %rbx, %rbx
    jz    .reduce
.tail_loop:
    vmovsd (%rax), %xmm4          # A[i][j]
    vmovsd (%r12), %xmm5          # x[j]
    vmulsd %xmm5, %xmm4, %xmm4    # A * x
    vaddsd %xmm4, %xmm2, %xmm2    # accA +=

    vmovsd (%r14), %xmm6          # B[i][j]
    vmulsd %xmm5, %xmm6, %xmm6    # B * x
    vaddsd %xmm6, %xmm3, %xmm3    # accB +=

    addq  $8, %rax
    addq  $8, %r14
    addq  $8, %r12
    decq  %rbx
    jnz   .tail_loop

    # ---- horizontal reduction of the two accumulators ----
.reduce:
    vextractf128 $1, %ymm2, %xmm4 # high half of accA
    vaddpd  %xmm2, %xmm4, %xmm4   # pair sums
    vhaddpd %xmm4, %xmm4, %xmm4   # xmm4 lane0 = sumA

    vextractf128 $1, %ymm3, %xmm5 # high half of accB
    vaddpd  %xmm3, %xmm5, %xmm5   # pair sums
    vhaddpd %xmm5, %xmm5, %xmm5   # xmm5 lane0 = sumB

    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm0, %xmm4, %xmm6    # alpha * sumA
    vmulsd %xmm1, %xmm5, %xmm7    # beta  * sumB
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r9)

    # advance to next row
    addq  $8, %r9
    addq  %r13, %r11              # offset += n
    incl  %r10d
    cmpl  %r13, %r10d
    jl    .row_loop

    vzeroupper
    popq  %r14
    popq  %r12
    popq  %rbx
    ret

    .size gesummv, .-gesummv
