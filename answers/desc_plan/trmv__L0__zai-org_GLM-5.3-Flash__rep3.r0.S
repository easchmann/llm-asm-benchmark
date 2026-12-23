# void trmv(long n, const double *L, const double *x, double *y)
#
# computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (lower triangular, row-major)
#
# System V AMD64, GNU assembler, AT&T syntax. AVX (256-bit) only, no AVX-512,
# no external calls. n >= 1, no array overlap, y write-only.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y

    lea     r9, [rdi*8]             # r9 = row stride in bytes = 8*n
    xor     r8d, r8d                # r8 = i = 0

outer:
    # --- per-row setup ---
    vxorpd  xmm0, xmm0, xmm0        # accumulator = 0 (4 lanes)
    lea     r11, [r8+1]             # count = i+1 elements in this row
    and     r11, -4                 # veclen = count & ~3 (multiple of 4)
    xor     r10d, r10d              # j = 0

    # --- vector part: j in [0, veclen), step 4 ---
.vec_loop:
    cmp     r10, r11
    jae     .reduce
    vmovupd ymm1, [rsi + r10*8]     # L[i, j..j+3]   (all j+3 <= i, valid)
    vmovupd ymm2, [rdx + r10*8]     # x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     r10, 4
    jmp     .vec_loop

    # --- horizontal reduction: 4 lanes -> low lane of xmm0 ---
.reduce:
    vextractf128 xmm1, ymm0, 1      # xmm1 = [a2, a3]
    vaddpd  xmm0, xmm0, xmm1        # xmm0 = [a0+a2, a1+a3]
    vhaddpd xmm0, xmm0, xmm0        # low lane = total vector partial sum

    # --- scalar tail: j in [veclen, i] ---
.tail_loop:
    cmp     r10, r8                 # while (j <= i)
    ja      .store
    vmovsd  xmm1, [rsi + r10*8]     # L[i, j]
    vmulsd  xmm1, xmm1, [rdx + r10*8]  # * x[j]
    vaddsd  xmm0, xmm0, xmm1        # accumulate
    inc     r10
    jmp     .tail_loop

    # --- store y[i], advance row pointers ---
.store:
    vmovsd  [rcx], xmm0             # y[i]
    add     rsi, r9                 # L row pointer += 8*n
    add     rcx, 8                  # y pointer += 8
    inc     r8                      # i++
    cmp     r8, rdi
    jl      outer                   # loop while i < n

    vzeroupper
    xor     eax, eax
    ret
    .size   trmv, .-trmv
