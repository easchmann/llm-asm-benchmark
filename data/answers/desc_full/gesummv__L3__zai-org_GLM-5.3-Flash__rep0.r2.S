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
# GNU assembler, AT&T syntax. Uses AVX (256-bit) instructions only.
#
# IMPORTANT correctness detail: any 128-bit VEX instruction that writes an
# XMM register also zeroes bits 255:128 of the corresponding YMM register.
# The scalar tail therefore accumulates into *separate* XMM registers
# (xmm8/xmm9) so it cannot clobber the vector accumulators (ymm2/ymm3).

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Save callee-saved registers we clobber
    pushq %rbx
    pushq %r12
    pushq %r14
    pushq %r15

    # Register plan:
    #   r15 = n
    #   r10 = row index i (r10d)
    #   r11 = element offset of current row start (i * n)
    #   rax = running pointer into A row
    #   r14 = running pointer into B row
    #   r12 = running pointer into x
    #   rbx = remaining column count j
    #   ymm2 = accumulator for A row products (vector part)
    #   ymm3 = accumulator for B row products (vector part)
    #   xmm8 / xmm9 = scalar tail accumulators for A and B
    #   rsi, rdx, r8, r9 = base pointers A, B, x, y (preserved)
    #   xmm0, xmm1 = alpha, beta (preserved)

    movq  %rdi, %r15              # r15 = n
    xorl  %r10d, %r10d            # i = 0
    xorl  %r11d, %r11d            # row element offset = i*n = 0

.row_loop:
    vxorpd %ymm2, %ymm2, %ymm2    # accA (vector part) = 0
    vxorpd %ymm3, %ymm3, %ymm3    # accB (vector part) = 0
    vxorpd %xmm8, %xmm8, %xmm8    # tail accA = 0
    vxorpd %xmm9, %xmm9, %xmm9    # tail accB = 0

    leaq  (%rsi,%r11,8), %rax     # &A[i*n]
    leaq  (%rdx,%r11,8), %r14     # &B[i*n]
    movq  %r8,  %r12              # restart x at x[0] each row
    movq  %r15, %rbx              # j = n (remaining columns)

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

    # ---- scalar tail for the remaining 0..3 columns ----
    # accumulates into xmm8/xmm9 ONLY (never xmm2/xmm3, so the upper
    # halves of ymm2/ymm3 holding vector partial sums stay intact)
.tail_check:
    testq %rbx, %rbx
    jz    .reduce
.tail_loop:
    vmovsd (%rax), %xmm4          # A[i][j]
    vmovsd (%r12), %xmm5          # x[j]
    vmulsd %xmm5, %xmm4, %xmm4    # A * x
    vaddsd %xmm4, %xmm8, %xmm8    # tailA +=

    vmovsd (%r14), %xmm4          # B[i][j]
    vmulpd %xmm5, %xmm4, %xmm4    # B * x  (vmulsd semantics on lane 0)
    vaddsd %xmm4, %xmm9, %xmm9    # tailB +=

    addq  $8, %rax
    addq  $8, %r14
    addq  $8, %r12
    decq  %rbx
    jnz   .tail_loop

    # ---- horizontal reduction of the vector accumulators ----
.reduce:
    vextractf128 $1, %ymm2, %xmm4 # xmm4 = [a2, a3]
    vaddpd  %xmm2, %xmm4, %xmm4   # xmm4 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm4, %xmm5    # xmm5 = [a1+a3, a0+a2]
    vaddsd  %xmm5, %xmm4, %xmm4   # xmm4 lane0 = vector sumA
    vaddsd  %xmm8, %xmm4, %xmm4   # + scalar tail => sumA

    vextractf128 $1, %ymm3, %xmm5 # xmm5 = [b2, b3]
    vaddpd  %xmm3, %xmm5, %xmm5   # xmm5 = [b0+b2, b1+b3]
    vpermilpd $1, %xmm5, %xmm6    # xmm6 lane0 = b1+b3
    vaddsd  %xmm6, %xmm5, %xmm5   # xmm5 lane0 = vector sumB
    vaddsd  %xmm9, %xmm5, %xmm5   # + scalar tail => sumB

    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm0, %xmm4, %xmm6    # alpha * sumA
    vmulsd %xmm1, %xmm5, %xmm7    # beta  * sumB
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r9)

    # advance to next row
    addq  $8, %r9
    addq  %r15, %r11              # row offset += n
    incl  %r10d
    cmpl  %r15d, %r10d
    jl    .row_loop

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r12
    popq  %rbx
    ret

    .size gesummv, .-gesummv
