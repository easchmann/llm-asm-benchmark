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

    # Save alpha and beta to callee-saved-ish scratch (xmm6, xmm7)
    # We are using only caller-saved registers otherwise, but let's keep
    # alpha/beta in xmm6/xmm7 to avoid clobbering xmm0/xmm1 in case they
    # are needed (they aren't per ABI, but it's safe).
    vmovsd  xmm6, xmm0          # alpha
    vmovsd  xmm7, xmm1          # beta

    # Compute 8*n into r12 for row advancement
    mov     r12, rdi
    shl     r12, 3              # r12 = 8*n

    # Compute vector loop limit: rax = n & -4
    mov     rax, rdi
    and     rax, -4

    # r10 = row index i
    xor     r10d, r10d

.Louter:
    # rsi -> A[i][0], rdx -> B[i][0]

    # Clear accumulators for A*dot and B*dot
    vpxor   ymm2, ymm2, ymm2
    vpxor   ymm3, ymm3, ymm3

    # Column index for vector part
    xor     r11d, r11d

    # Vector part: process 4 doubles at a time
    # Loop while r11 < rax (rax = n & -4)
    # Each iteration processes columns r11, r11+1, r11+2, r11+3
    # Memory address for x: r8 + r11*8
    # Memory address for A row: rsi + r11*8
    # Memory address for B row: rdx + r11*8

.Lvec_loop:
    cmp     r11, rax
    jge     .Lvec_done

    # Load x[j..j+3]
    vmovupd ymm4, (r8, r11, 8)

    # Load A[i][j..j+3], multiply, add to ymm2
    vmovupd ymm5, (rsi, r11, 8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5

    # Load B[i][j..j+3], multiply, add to ymm3
    vmovupd ymm5, (rdx, r11, 8)
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5

    add     r11, 4
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (4 doubles) to a single scalar in xmm2
    # Lanes: [d0, d1, d2, d3]
    # Step 1: Add upper 128-bit lane to lower 128-bit lane
    #   [d0+d2, d1+d3]
    # Step 2: Shuffle and add to get sum
    #   Swap to [d1+d3, d0+d2], add to get [d0+d1+d2+d3, ...]

    # Extract upper 128 bits of ymm2 into xmm5
    vmovhpd xmm5, ymm2
    # Now xmm5 = [d2, d3], xmm2 (lower) = [d0, d1]
    vaddpd  xmm5, xmm2, xmm5    # xmm5 = [d0+d2, d1+d3]
    # Now swap the two elements in xmm5 and add to itself
    vshufpd xmm4, xmm5, xmm5, 1 # xmm4 = [d1+d3, d0+d2]
    vaddpd  xmm2, xmm5, xmm4    # xmm2 = [d0+d2+d1+d3, ...]

    # Reduce ymm3 (4 doubles) to a single scalar in xmm3
    vmovhpd xmm5, ymm3
    vaddpd  xmm5, xmm3, xmm5    # xmm5 = [d0+d2, d1+d3]
    vshufpd xmm4, xmm5, xmm5, 1 # xmm4 = [d1+d3, d0+d2]
    vaddpd  xmm3, xmm5, xmm4    # xmm3 = [d0+d2+d1+d3, ...]

    # Scalar tail: process remaining columns from rax to n-1
    # r11 is currently = rax (multiple of 4)
    # rdi = n

.Lscalar_loop:
    cmp     r11, rdi
    jge     .Lscalar_done

    # Load x[j]
    vmovsd  xmm4, (r8, r11, 8)

    # A[i][j] * x[j]
    vmovsd  xmm5, (rsi, r11, 8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm2, xmm2, xmm5

    # B[i][j] * x[j]
    vmovsd  xmm5, (rdx, r11, 8)
    vmulsd  xmm5, xmm5, xmm4
    vaddsd  xmm3, xmm3, xmm5

    inc     r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # Write tmp[i] = A-dot sum
    vmovsd  (rcx, r10, 8), xmm2

    # Compute y[i] = alpha * A-dot + beta * B-dot
    vmulsd  xmm4, xmm6, xmm2    # alpha * A-dot
    vmulsd  xmm5, xmm7, xmm3    # beta * B-dot
    vaddsd  xmm4, xmm4, xmm5    # y[i]
    vmovsd  (r9, r10, 8), xmm4

    # Advance to next row
    inc     r10
    add     rsi, r12
    add     rdx, r12

    cmp     r10, rdi
    jl      .Louter

    vzeroupper
    ret

    .size gesummv, .-gesummv
