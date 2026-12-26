# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# x1 += A*y_1 ; x2 += A^T*y_2
# GNU assembler, AT&T syntax, System V x86-64, AVX only (no AVX-512)

    .text
    .globl  mvt
    .type   mvt, @function

# Register map (all caller-saved):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = pointer to current row of A (advances by 8*n bytes per row)
#   r10 = row index i
#   r11 = column index j
#   rax = n & -4  (vector column count)
#   ymm2 = accumulator for dot product of row i with y_1
#   ymm3 = y_2[i] broadcast
#   ymm0, ymm1, ymm4, ymm5 = temporaries

mvt:
    mov     rax, rdi
    and     rax, -4             # rax = n & -4 (number of columns done with vectors)
    xor     r10d, r10d          # i = 0
    test    rdi, rdi
    jz      .Ldone              # (n >= 1, but be safe)

.Lrow_loop:
    vxorpd  ymm2, ymm2, ymm2            # sum = 0
    vbroadcastsd ymm3, qword ptr [r8 + 8*r10]   # ymm3 = y_2[i]

    xor     r11d, r11d          # j = 0

.Lvec_loop:
    cmp     r11, rax
    jae     .Lscalar_loop
    vmovupd ymm0, [r9 + 8*r11]          # A[i][j..j+3]
    vmovupd ymm1, [rcx + 8*r11]         # y_1[j..j+3]
    vmulpd  ymm0, ymm0, ymm1
    vaddpd  ymm2, ymm2, ymm0            # accumulate dot product
    vmovupd ymm4, [rdx + 8*r11]         # x2[j..j+3]
    vmulpd  ymm4, ymm4, ymm3            # += A[i][j..j+3] * y_2[i]
    vmovupd [rdx + 8*r11], ymm4
    add     r11, 4
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     r11, rdi
    jae     .Lstore_x1
    vmovsd  xmm0, [r9 + 8*r11]          # A[i][j]
    vmulsd  xmm0, xmm0, [rcx + 8*r11]   # * y_1[j]
    vaddsd  xmm2, xmm2, xmm0
    vmovsd  xmm4, [rdx + 8*r11]         # x2[j]
    vmulsd  xmm4, xmm4, xmm3            # += A[i][j] * y_2[i]
    vmovsd  [rdx + 8*r11], xmm4
    inc     r11
    jmp     .Lscalar_loop

.Lstore_x1:
    # Horizontal sum of ymm2's four lanes into the low lane
    vextractf128 xmm0, ymm2, 1
    vaddpd  xmm0, xmm0, xmm2            # lane0+lane2, lane1+lane3
    vpermilpd xmm1, xmm0, 1
    vaddsd  xmm0, xmm0, xmm1
    # x1[i] += sum
    vaddsd  xmm0, xmm0, [rsi + 8*r10]
    vmovsd  [rsi + 8*r10], xmm0

    # Advance row pointer by 8*n bytes
    lea     r11, [rdi*8]
    add     r9, r11

    inc     r10
    cmp     r10, rdi
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   mvt, . - mvt
