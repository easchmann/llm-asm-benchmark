# void trmv(long n, const double *L, const double *x, double *y)
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j]  (lower triangle of row-major L)

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     r8d, r8d                 # i = 0

.Lrow:
    vxorps  ymm0, ymm0, ymm0         # clear accumulator (partial sums, 4 lanes)
    lea     r10, [r8 + 1]            # r10 = i + 1 (entries per row to use)
    mov     r11, r10
    and     r11, -4                  # r11 = largest multiple of 4 <= i+1
    xor     r9d, r9d                 # j = 0

    # --- vector part: j runs 0 .. r11-1 in steps of 4 ---
.Lvec:
    cmp     r9, r11
    jae     .Lvec_done
    vmovupd xmm1, [rdx + 8*r9]       # x[j..j+3] (zero-extends ymm1 upper)
    vmulpd  ymm1, ymm1, [rsi + 8*r9] # L[i][j..j+3] * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 4
    jmp     .Lvec
.Lvec_done:

    # --- horizontal reduce: 4 lanes -> scalar sum in low 64 bits of xmm2 ---
    vextractf128 xmm2, ymm0, 1       # xmm2 = [s2, s3]
    vaddpd  xmm2, xmm2, xmm0         # xmm2 = [s0+s2, s1+s3]
    vhaddpd xmm2, xmm2, xmm2         # low lane = (s0+s2)+(s1+s3), high = same

    # --- scalar tail: j runs r11 .. i ---
.Lscal:
    cmp     r9, r10
    jae     .Lscal_done
    vmulsd  xmm1, xmm2, [rsi + 8*r9] # L[i][j] * x[j]
    vaddsd  xmm2, xmm2, xmm1
    inc     r9
    jmp     .Lscal
.Lscal_done:

    # --- store y[i] and advance to the next row of L ---
    vmovsd  [rcx + 8*r8], xmm2
    mov     rax, rdi
    shl     rax, 3                   # 8 * n
    add     rsi, rax                 # row pointer += 8*n
    inc     r8
    cmp     r8, rdi
    jb      .Lrow

    vzeroupper
    ret
    .size  trmv, .-trmv
