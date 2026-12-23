.file   "atax.S"
.text
.globl  atax
.type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # r11 = n rounded down to multiple of 4
    mov     r11, rsi
    and     r11, -4

    # Clear y to zero
    xor     r10, r10                # j = 0
    vxorpd  ymm0, ymm0, ymm0        # zero vector
.Lclear_vec:
    cmp     r10, r11
    jge     .Lclear_sca
    vmovupd YMMWORD PTR [r8 + 8*r10], ymm0
    add     r10, 4
    jmp     .Lclear_vec
.Lclear_sca:
    cmp     r10, rsi
    jge     .Lrow_loop
    vmovsd  QWORD PTR [r8 + 8*r10], xmm0
    inc     r10
    jmp     .Lclear_sca

# Outer loop over rows (i = 0 .. m-1)
.Lrow_loop:
    # Dot product: s = sum_j A[i][j] * x[j]
    vxorpd  ymm0, ymm0, ymm0        # accumulator
    xor     r10, r10                # j = 0
.Ldot_vec:
    cmp     r10, r11
    jge     .Ldot_sca
    vmovupd ymm1, YMMWORD PTR [rdx + 8*r10]   # A[i][j..j+3]
    vmovupd ymm2, YMMWORD PTR [rcx + 8*r10]   # x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     r10, 4
    jmp     .Ldot_vec
.Ldot_sca:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    # xmm0[0] now holds the sum of the four lanes
    cmp     r10, rsi
    jge     .Ldot_done
.Ldot_sca_loop:
    vmovsd  xmm1, QWORD PTR [rdx + 8*r10]
    vmulsd  xmm1, xmm1, QWORD PTR [rcx + 8*r10]
    vaddsd  xmm0, xmm0, xmm1
    inc     r10
    cmp     r10, rsi
    jl      .Ldot_sca_loop
.Ldot_done:
    # Store s to tmp[i]
    vmovsd  QWORD PTR [r9], xmm0

    # Update y: y[j] += A[i][j] * s
    vbroadcastsd ymm1, QWORD PTR [r9]   # broadcast s to four lanes
    xor     r10, r10                    # j = 0
.Lupd_vec:
    cmp     r10, r11
    jge     .Lupd_sca
    vmovupd ymm2, YMMWORD PTR [rdx + 8*r10]   # A[i][j..j+3]
    vmulpd  ymm2, ymm2, ymm1
    vaddpd  ymm2, ymm2, YMMWORD PTR [r8 + 8*r10]
    vmovupd YMMWORD PTR [r8 + 8*r10], ymm2
    add     r10, 4
    jmp     .Lupd_vec
.Lupd_sca:
    cmp     r10, rsi
    jge     .Lnext_row
.Lupd_sca_loop:
    vmovsd  xmm2, QWORD PTR [rdx + 8*r10]
    vmulsd  xmm2, xmm2, xmm0
    vaddsd  xmm2, xmm2, QWORD PTR [r8 + 8*r10]
    vmovsd  QWORD PTR [r8 + 8*r10], xmm2
    inc     r10
    cmp     r10, rsi
    jl      .Lupd_sca_loop

.Lnext_row:
    # Advance to next row
    lea     rdx, [rdx + 8*rsi]   # A += n*8
    add     r9, 8                # tmp += 8
    dec     rdi                  # m--
    jnz     .Lrow_loop

    vzeroupper
    ret

.size   atax, .-atax
