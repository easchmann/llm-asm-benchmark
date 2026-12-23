# x86-64 Linux, System V calling convention
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # On entry:
    #   rdi = n
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y
    #   xmm0 = alpha
    #   xmm1 = beta

    # Save xmm0 (alpha) and xmm1 (beta) to ymm registers so we don't
    # destroy the incoming values.  We'll use ymm6 for alpha and ymm7 for beta.
    vmovsd  xmm6, xmm0          # alpha in xmm6 (lower half of ymm6)
    vmovsd  xmm7, xmm1          # beta in xmm7 (lower half of ymm7)

    # rdi = n.  Compute rax = n & -4 (largest multiple of 4 <= n).
    mov     rax, rdi
    and     rax, -4

    # r10 = i (row index)
    mov     r10, 0

.Louter:
    # Process row i
    # rsi points to A[i][0], rdx points to B[i][0]

    # Clear accumulators ymm2 (for A*dot) and ymm3 (for B*dot)
    vpxor   ymm2, ymm2, ymm2
    vpxor   ymm3, ymm3, ymm3

    # r11 = j (column index for vector part)
    mov     r11, 0

    # Vector part: j from 0 to rax, step 4
    # A row is at rsi + 8*j, x is at r8 + 8*j
.Lvec_loop:
    cmp     r11, rax
    jge     .Lvec_done

    # Load x[j..j+3]
    vmovupd ymm4, 8(r8, r11, 8)

    # Load A[i][j..j+3]
    vmovupd ymm5, 8(rsi, r11, 8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5

    # Load B[i][j..j+3]
    vmovupd ymm5, 8(rdx, r11, 8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r11, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to a scalar: sum the 4 doubles in ymm2
    # ymm2 has lanes: [d0, d1, d2, d3] in 4 64-bit slots
    # We need to sum them.  Use shufpd + addpd approach.

    # Reduce ymm2:
    #   tmp = ymm2[2..3] (upper 128 bits)
    #   add to lower 128 bits -> [d0+d2, d1+d3]
    #   then swap and add -> [d0+d2+d1+d3, ...]
    #   take low double

    vmovhpd xmm5, ymm2          # xmm5 = upper 128 bits of ymm2 = [d2, d3]
    vaddpd  xmm4, xmm2, xmm5    # xmm4 = [d0+d2, d1+d3]
    vshufpd xmm5, xmm4, xmm4, 1 # xmm5 = [d1+d3, d0+d2]
    vaddsd  xmm2, xmm4, xmm5    # xmm2 = [d0+d1+d2+d3, ...]

    # Similarly for ymm3
    vmovhpd xmm5, ymm3          # xmm5 = upper 128 bits of ymm3 = [d2, d3]
    vaddpd  xmm4, xmm3, xmm5    # xmm4 = [d0+d2, d1+d3]
    vshufpd xmm5, xmm4, xmm4, 1 # xmm5 = [d1+d3, d0+d2]
    vaddsd  xmm3, xmm4, xmm5    # xmm3 = B-dot sum

    # Now xmm2 (low) = A partial dot, xmm3 (low) = B partial dot
    # Continue with scalar tail for j from rax to n
    # r11 currently holds rax; continue scalar loop from there.

    # Scalar tail
.Lscalar_loop:
    cmp     r11, rdi
    jge     .Lscalar_done

    # Load x[j]
    vmovsd  xmm4, 8(r8, r11, 8)

    # A[i][j] * x[j]
    vmovsd  xmm5, 8(rsi, r11, 8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5

    # B[i][j] * x[j]
    vmovsd  xmm5, 8(rdx, r11, 8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5

    add     r11, 1
    jmp     .Lscalar_loop

.Lscalar_done:
    # tmp[i] = A-sum (xmm2)
    vmovsd  8(rcx, r10, 8), xmm2

    # y[i] = alpha * A-sum + beta * B-sum
    # alpha is in xmm6, beta in xmm7
    vmulsd  xmm4, xmm6, xmm2    # alpha * A-sum
    vmulsd  xmm5, xmm7, xmm3    # beta * B-sum
    vaddsd  xmm4, xmm4, xmm5    # result
    vmovsd  8(r9, r10, 8), xmm4

    # Advance to next row
    inc     r10
    # rsi += 8*n, rdx += 8*n
    # We can compute 8*n once.  Let's use a scratch: we know n is in rdi.
    mov     r11, rdi
    shl     r11, 3              # r11 = 8*n
    add     rsi, r11
    add     rdx, r11

    cmp     r10, rdi
    jl      .Louter

    vzeroupper
    ret

    .size gesummv, .-gesummv
