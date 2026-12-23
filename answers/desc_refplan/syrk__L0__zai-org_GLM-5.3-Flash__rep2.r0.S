# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes: for each row i, for j <= i:
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# The upper triangle of C (j > i) is left untouched.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) for the dot products; no function calls.

    .text
    .globl  syrk
syrk:
    # Args: rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
    push    rbx
    mov     rbx, rsi                 # rbx = m
    and     rbx, -4                  # rbx = m rounded down to a multiple of 4 (vector bound)
    mov     r9,  rdx                 # r9 = current row of C (row 0 initially)
    mov     r8,  rcx                 # r8 = row i of A (row 0 initially)
    xor     rdx, rdx                 # rdx = i = 0 (C pointer already saved in r9)

.Lrow_loop:                          # ---- loop over i ----
    mov     r10, rcx                 # r10 = row j of A, restarts at A[0][0] for each i
    xor     r11, r11                 # r11 = j = 0

.Lcol_loop:                          # ---- loop over j, 0 .. i ----
    xor     rax, rax                 # rax = k = 0
    vxorps  ymm2, ymm2, ymm2         # accumulator = 0
    cmp     rax, rbx
    jae     .Lvec_tail               # m < 4: skip vectorized part entirely
.Lvec_loop:                          # ---- k < (m & ~3), 4 at a time ----
    vmovups ymm3, [r8 + rax*8]       # A[i][k .. k+3]   (unaligned load is fine)
    vmulps  ymm3, ymm3, [r10 + rax*8]  # * A[j][k .. k+3]
    vaddps  ymm2, ymm2, ymm3
    add     rax, 4
    cmp     rax, rbx
    jb      .Lvec_loop
.Lvec_tail:
    # Reduce the 4 lanes to one scalar in xmm2[63:0]
    vextractf128 xmm3, ymm2, 1
    vaddps  xmm2, xmm2, xmm3         # [s0+s2, s1+s3, s0+s2, s1+s3]
    vhaddps xmm2, xmm2, xmm2         # lane0 = (s0+s2) + (s1+s3) = dot(vector part)
.Lscal_loop:                         # ---- scalar tail: k < m ----
    cmp     rax, rsi
    jae     .Lscal_done
    vmovsd  xmm3, [r8 + rax*8]       # A[i][k]
    vmulsd  xmm3, xmm3, [r10 + rax*8]  # * A[j][k]
    vaddsd  xmm2, xmm2, xmm3
    inc     rax
    jmp     .Lscal_loop
.Lscal_done:
    vmulsd  xmm2, xmm2, xmm0         # alpha * d
    vmovsd  xmm3, [r9 + r11*8]       # C[i][j]
    vmulsd  xmm3, xmm3, xmm1         # beta * C[i][j]
    vaddsd  xmm3, xmm3, xmm2         # beta*C[i][j] + alpha*d
    vmovsd  [r9 + r11*8], xmm3       # store back (only j <= i touched)

    lea     r10, [r10 + rsi*8]       # advance row-j pointer by 8*m
    inc     r11
    cmp     r11, rdx                 # j <= i ?
    jle     .Lcol_loop

    lea     r9,  [r9 + rdi*8]        # advance C row pointer by 8*n
    lea     r8,  [r8 + rsi*8]        # advance row-i pointer by 8*m
    inc     rdx                      # i++
    cmp     rdx, rdi                 # i < n ?
    jb      .Lrow_loop

    pop     rbx
    vzeroupper
    ret
