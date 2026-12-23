#include <immintrin.h>

.globl bicg
.type bicg, @function
bicg:
    # Prologue: load 7th argument (r) from stack
    movq    8(%rsp), %r10          # r10 = r

    # Registers:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r
    # rax = column index j
    # r11 = m & -4 (vector loop limit)

    movq    %rdi, %r11             # r11 = m
    andq    $-4, %r11              # r11 = m rounded down to multiple of 4

    # ------------------------------------------------------------
    # 1. Clear s (m elements) to zero
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xorq    %rax, %rax             # j = 0
.clear_vec:
    cmpq    %r11, %rax
    jge     .clear_scl
    vmovupd %ymm0, (%rcx, %rax, 8) # store 4 zeros
    addq    $4, %rax
    jmp     .clear_vec
.clear_scl:
    cmpq    %rdi, %rax
    jge     .rows_loop
    vmovsd  %xmm0, (%rcx, %rax, 8) # store 1 zero
    incq    %rax
    jmp     .clear_scl

    # ------------------------------------------------------------
    # 2. Main loop over rows (n iterations)
    # ------------------------------------------------------------
.rows_loop:
    testq   %rsi, %rsi
    jz      .done

    # Broadcast r[i] to ymm3, also keep scalar in xmm1
    vmovsd  (%r10), %xmm1          # xmm1 = r[i]
    vbroadcastsd %xmm1, %ymm3      # ymm3 = [r[i], r[i], r[i], r[i]]

    vxorpd  %ymm2, %ymm2, %ymm2    # ymm2 = dot product accumulator (vector)
    vxorpd  %xmm0, %xmm0, %xmm0    # xmm0 = dot product accumulator (scalar)
    xorq    %rax, %rax             # j = 0

    # ---- vector part (4 columns per iteration) ----
.vec_loop:
    cmpq    %r11, %rax
    jge     .scl_loop

    vmovupd (%rdx, %rax, 8), %ymm4         # ymm4 = A[i][j..j+3]
    vmovupd (%r9, %rax, 8), %ymm5          # ymm5 = p[j..j+3]

    vmulpd  %ymm4, %ymm5, %ymm5            # ymm5 = A * p
    vaddpd  %ymm5, %ymm2, %ymm2            # ymm2 += A * p

    vmulpd  %ymm4, %ymm3, %ymm5            # ymm5 = A * r[i]
    vmovupd (%rcx, %rax, 8), %ymm4         # ymm4 = s[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4            # ymm4 += A * r[i]
    vmovupd %ymm4, (%rcx, %rax, 8)         # store back to s

    addq    $4, %rax
    jmp     .vec_loop

    # ---- scalar part (remaining columns) ----
.scl_loop:
    cmpq    %rdi, %rax
    jge     .reduce_store

    vmovsd  (%rdx, %rax, 8), %xmm4         # xmm4 = A[i][j]
    vmovsd  (%r9, %rax, 8), %xmm5          # xmm5 = p[j]

    vmulsd  %xmm4, %xmm5, %xmm5            # xmm5 = A * p
    vaddsd  %xmm5, %xmm0, %xmm0            # xmm0 += A * p

    vmulsd  %xmm4, %xmm1, %xmm5            # xmm5 = A * r[i]
    vaddsd  (%rcx, %rax, 8), %xmm5, %xmm5  # xmm5 += s[j]
    vmovsd  %xmm5, (%rcx, %rax, 8)         # store back to s

    incq    %rax
    jmp     .scl_loop

    # ---- reduce vector accumulator, add scalar, store q[i] ----
.reduce_store:
    # Reduce ymm2 (4 doubles) to a single double in xmm2
    vextractf128 $1, %ymm2, %xmm1          # xmm1 = high 128 bits of ymm2
    vaddpd  %xmm1, %xmm2, %xmm2            # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2            # xmm2[0] += xmm2[1]
    vaddsd  %xmm2, %xmm0, %xmm0            # xmm0 = total dot product

    vmovsd  %xmm0, (%r8)                   # q[i] = dot product

    # Advance to next row
    leaq    (%rdx, %rdi, 8), %rdx          # A += m * 8 (next row)
    addq    $8, %r10                       # r += 1
    addq    $8, %r8                        # q += 1
    decq    %rsi                           # n--
    jnz     .rows_loop

.done:
    vzeroupper
    ret
.size bicg, .-bicg
