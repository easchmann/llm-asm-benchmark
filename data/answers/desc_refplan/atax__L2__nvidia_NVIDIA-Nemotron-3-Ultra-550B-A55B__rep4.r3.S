.code64
.file   "atax.S"
.text
.globl  atax
.type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # r11 = n rounded down to multiple of 4
    mov     %rsi, %r11
    and     $-4, %r11

    # Clear y to zero
    vxorpd  %ymm0, %ymm0, %ymm0       # zero vector
    xor     %r10, %r10                # j = 0
.Lclear_vec:
    cmp     %r10, %r11
    jge     .Lclear_sca
    vmovupd %ymm0, (%r8, %r10, 8)
    add     $4, %r10
    jmp     .Lclear_vec
.Lclear_sca:
    cmp     %r10, %rsi
    jge     .Lrow_loop
    vmovsd  %xmm0, (%r8, %r10, 8)
    inc     %r10
    jmp     .Lclear_sca

# Outer loop over rows (i = 0 .. m-1)
.Lrow_loop:
    # Dot product: s = sum_j A[i][j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator
    xor     %r10, %r10                # j = 0
.Ldot_vec:
    cmp     %r10, %r11
    jge     .Ldot_sca
    vmovupd (%rdx, %r10, 8), %ymm1    # A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r10
    jmp     .Ldot_vec
.Ldot_sca:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0[0] now holds the sum of the four lanes
    cmp     %r10, %rsi
    jge     .Ldot_done
.Ldot_sca_loop:
    vmovsd  (%rdx, %r10, 8), %xmm1
    vmulsd  (%rcx, %r10, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r10
    cmp     %r10, %rsi
    jl      .Ldot_sca_loop
.Ldot_done:
    # Store s to tmp[i]
    vmovsd  %xmm0, (%r9)

    # Broadcast s to ymm1 for vector update
    vbroadcastsd %xmm0, %ymm1

    # Update y: y[j] += A[i][j] * s
    xor     %r10, %r10                # j = 0
.Lupd_vec:
    cmp     %r10, %r11
    jge     .Lupd_sca
    vmovupd (%rdx, %r10, 8), %ymm2    # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8, %r10, 8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %r10, 8)
    add     $4, %r10
    jmp     .Lupd_vec
.Lupd_sca:
    cmp     %r10, %rsi
    jge     .Lnext_row
.Lupd_sca_loop:
    vmovsd  (%rdx, %r10, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r8, %r10, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8, %r10, 8)
    inc     %r10
    cmp     %r10, %rsi
    jl      .Lupd_sca_loop

.Lnext_row:
    # Advance to next row
    lea     (%rdx, %rsi, 8), %rdx     # A += n*8
    add     $8, %r9                   # tmp += 8
    dec     %rdi                      # m--
    jnz     .Lrow_loop

    vzeroupper
    ret

.size   atax, .-atax
