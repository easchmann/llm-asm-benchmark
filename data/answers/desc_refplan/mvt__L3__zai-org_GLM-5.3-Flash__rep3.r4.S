# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# x1 += A*y_1 ; x2 += A^T*y_2
# GNU assembler (AT&T syntax), System V x86-64 Linux, AVX only (no AVX-512)

    .text
    .globl  mvt
    .type   mvt, @function

# Register map (all caller-saved, nothing saved):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = pointer to current row of A (advances by 8*n bytes per row)
#   r10 = row index i
#   r11 = column index j / scratch for row stride
#   rax = n & -4  (number of columns handled with vectors)
#   ymm2 = accumulator for dot product of row i with y_1 (four lanes)
#   ymm3 = y_2[i] broadcast (low 64 bits used in scalar tail)
#   ymm0, ymm1, ymm4, ymm5 = temporaries
#   xmm6 = scalar tail accumulation of the dot product
#
# NOTE: any VEX-128 instruction with an XMM destination zeroes bits 128..255
# of the corresponding YMM register, so ymm2's upper lanes must not be
# touched by xmm-destination instructions; the tail is kept in xmm6.

mvt:
    mov     %rdi, %rax
    and     $-4, %rax              # rax = n & -4 (vector column count)
    xor     %r10d, %r10d           # i = 0
    test    %rdi, %rdi
    jz      .Ldone                 # n >= 1 guaranteed, but stay safe

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2            # vector accumulator = 0
    vxorpd  %xmm6, %xmm6, %xmm6            # scalar tail accumulator = 0
    vbroadcastsd (%r8,%r10,8), %ymm3       # ymm3 = y_2[i]

    xor     %r11d, %r11d           # j = 0

.Lvec_loop:
    cmp     %rax, %r11
    jae     .Lscalar_loop
    vmovupd (%r9,%r11,8), %ymm0            # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm1           # y_1[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm1            # A * y_1
    vaddpd  %ymm1, %ymm2, %ymm2            # accumulate dot product (4 lanes)
    vmulpd  %ymm3, %ymm0, %ymm5            # A[i][j..j+3] * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm4           # x2[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4            # x2 += A * y_2[i]
    vmovupd %ymm4, (%rdx,%r11,8)
    add     $4, %r11
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %rdi, %r11
    jae     .Lstore_x1
    vmovsd  (%r9,%r11,8), %xmm0            # A[i][j] (fresh load, ymm0 not reused)
    vmulsd  (%rcx,%r11,8), %xmm0, %xmm1    # A[i][j] * y_1[j]
    vaddsd  %xmm1, %xmm6, %xmm6            # tail sum += A[i][j] * y_1[j]
    vmulsd  %xmm3, %xmm0, %xmm5            # A[i][j] * y_2[i]
    vmovsd  (%rdx,%r11,8), %xmm4           # x2[j]
    vaddsd  %xmm5, %xmm4, %xmm4            # x2[j] += A[i][j] * y_2[i]
    vmovsd  %xmm4, (%rdx,%r11,8)
    inc     %r11
    jmp     .Lscalar_loop

.Lstore_x1:
    # Horizontal sum of ymm2's four lanes (extract high part first: no
    # XMM-destination instruction may write ymm2's containing register).
    vextractf128 $1, %ymm2, %xmm1          # xmm1 = lanes 2,3
    vextractf128 $0, %ymm2, %xmm0          # xmm0 = lanes 0,1
    vaddpd   %xmm1, %xmm0, %xmm0           # (l0+l2, l1+l3)
    vpermilpd $1, %xmm0, %xmm1             # (l1+l3, l0+l2)
    vaddsd   %xmm1, %xmm0, %xmm0           # l0+l1+l2+l3  (zeroes ymm0 upper: ok now)
    vaddsd   %xmm6, %xmm0, %xmm0           # add scalar tail part

    # x1[i] += sum
    vaddsd   (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd   %xmm0, (%rsi,%r10,8)

    # Advance row pointer by 8*n bytes
    imul     $8, %rdi, %r11
    add      %r11, %r9

    inc     %r10
    cmp     %rdi, %r10
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   mvt, . - mvt
