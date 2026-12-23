/*
 * atax.S - computes y = A^T * (A * x) for an m x n matrix A
 *
 * Calling convention: System V AMD64
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Uses AVX (256-bit) instructions. No AVX-512.
 */

.section .text
.balign 16
.globl atax
.type  atax,@function
atax:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Copy arguments to callee-saved registers ---------- */
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = x
    movq    %r8,  %rbx          # rbx = y
    movq    %r9,  %rbp          # rbp = tmp

    /* ---------- Precompute constants ---------- */
    movq    %r13, %r10
    shlq    $3, %r10            # r10 = n * 8  (row stride in bytes)

    movq    %r13, %r11
    andq    $-4, %r11           # r11 = n & ~3
    shlq    $3, %r11            # r11 = (n & ~3) * 8  (vector loop bound in bytes)

/* ================================================================
 * Step 1: tmp = A * x
 * ================================================================ */
    xorq    %rdi, %rdi          # i = 0
    movq    %r14, %r8           # r8  = current row pointer (A + i*n*8)
    movq    %rbp, %r9           # r9  = current tmp pointer (tmp + i*8)

.Louter1:
    vxorpd  %ymm0, %ymm0, %ymm0 # clear accumulator (4 partial sums)

    /* ---- Vector loop: process 4 doubles per iteration ---- */
    xorq    %rsi, %rsi          # byte offset j*8
.Linner1_vec:
    vmovupd (%r8,%rsi), %ymm1           # load A[i, j:j+3]
    vmulpd  (%r15,%rsi), %ymm1, %ymm1   # multiply by x[j:j+3]
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate
    addq    $32, %rsi
    cmpq    %r11, %rsi
    jl      .Linner1_vec

    /* ---- Horizontal reduction of ymm0 to a scalar ---- */
    vextractf128 $1, %ymm0, %xmm1       # high 128 bits
    vaddpd    %xmm1, %xmm0, %xmm0       # add high to low
    vshufpd   $0x1, %xmm0, %xmm0, %xmm1 # swap the two doubles
    vaddpd    %xmm1, %xmm0, %xmm0       # xmm0[0] = sum of all 4 elements

    /* ---- Scalar remainder loop ---- */
    movq    %r11, %rdx
    shrq    $3, %rdx                    # rdx = n & ~3
.Linner1_scalar:
    cmpq    %r13, %rdx
    jge     .Linner1_scalar_done
    vmovsd  (%r8,%rdx,8), %xmm1
    vmulsd  (%r15,%rdx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     .Linner1_scalar
.Linner1_scalar_done:

    /* ---- Store result ---- */
    vmovsd  %xmm0, (%r9)                # tmp[i] = sum

    /* ---- Advance outer loop ---- */
    addq    %r10, %r8                   # next row of A
    addq    $8, %r9                     # next tmp slot
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Louter1

/* ================================================================
 * Step 2: y = A^T * tmp
 * ================================================================ */
    /* ---- Zero the output vector y ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.Lzero_y_vec:
    cmpq    %r11, %rsi
    jge     .Lzero_y_vec_done
    vmovupd %ymm0, (%rbx,%rsi)
    addq    $32, %rsi
    jmp     .Lzero_y_vec
.Lzero_y_vec_done:

    movq    %r11, %rdx
    shrq    $3, %rdx
.Lzero_y_scalar:
    cmpq    %r13, %rdx
    jge     .Lzero_y_scalar_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdx,8)
    incq    %rdx
    jmp     .Lzero_y_scalar
.Lzero_y_scalar_done:

    /* ---- Outer loop over rows i = 0 .. m-1 ---- */
    xorq    %rdi, %rdi
    movq    %r14, %r8                   # r8 = current row pointer
    movq    %rbp, %r9                   # r9 = current tmp pointer

.Louter2:
    /* Load tmp[i] and broadcast to all 4 lanes of ymm2 */
    vmovsd      (%r9), %xmm3
    vbroadcastsd %xmm3, %ymm2

    /* ---- Vector loop ---- */
    xorq    %rsi, %rsi
.Linner2_vec:
    cmpq    %r11, %rsi
    jge     .Linner2_vec_done
    vmovupd (%rbx,%rsi), %ymm0          # load y[j:j+3]
    vmovupd (%r8,%rsi),  %ymm1          # load A[i, j:j+3]
    vmulpd  %ymm2, %ymm1, %ymm1         # multiply by tmp[i]
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate
    vmovupd %ymm0, (%rbx,%rsi)          # store back
    addq    $32, %rsi
    jmp     .Linner2_vec
.Linner2_vec_done:

    /* ---- Scalar remainder loop ---- */
    movq    %r11, %rdx
    shrq    $3, %rdx
.Linner2_scalar:
    cmpq    %r13, %rdx
    jge     .Linner2_scalar_done
    vmovsd  (%rbx,%rdx,8), %xmm0        # load y[rdx]
    vmovsd  (%r8,%rdx,8),  %xmm1        # load A[i, rdx]
    vmulsd  %xmm3, %xmm1, %xmm1         # multiply by tmp[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdx,8)        # store y[rdx]
    incq    %rdx
    jmp     .Linner2_scalar
.Linner2_scalar_done:

    /* ---- Advance outer loop ---- */
    addq    %r10, %r8
    addq    $8, %r9
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Louter2

/* ---------- Clean up AVX state and restore callee-saved registers ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
