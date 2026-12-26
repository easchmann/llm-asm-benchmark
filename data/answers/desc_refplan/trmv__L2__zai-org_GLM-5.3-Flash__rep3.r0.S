# void trmv(long n, const double *L, const double *x, double *y)
# y = L*x, L lower triangular n x n row-major (only j <= i used)
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (no AVX-512, no FMA).

    .text
    .globl  trmv
    .p2align 4
trmv:
    # n in rdi, L in rsi, x in rdx, y in rcx
    mov     rax, rdi
    shl     rax, 3              # rax = 8*n : row stride of L in bytes
    xor     r8d, r8d            # r8 = i (row index)

.Lrow:
    lea     r10, [r8 + 1]       # r10 = i + 1 (entries of row i to use)
    mov     r11, r10
    and     r11, -4             # r11 = largest multiple of 4 <= i+1 (vector limit)

    vxorpd  ymm0, ymm0, ymm0    # accumulator for the 4-way partial sums
    xor     r9d, r9d            # r9 = j (column index)

.Lvec:
    cmp     r9, r11
    jae     .Lreduce
    vmovupd ymm2, [rdx + r9*8]          # x[j..j+3]
    vmulpd  ymm1, ymm2, [rsi + r9*8]    # L[i][j..j+3] * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 4
    jmp     .Lvec

.Lreduce:
    vextractf128 xmm1, ymm0, 1          # high two doubles
    vaddpd  xmm0, xmm0, xmm1            # pairwise add of the four lane sums
    vhaddpd xmm0, xmm0, xmm0            # horizontal add pass 1
    vhaddpd xmm0, xmm0, xmm0            # total of the vector part in lane 0

    vxorpd  xmm2, xmm2, xmm2            # scalar tail accumulator

.Ltail:
    cmp     r9, r10
    jae     .Lstore                     # j > i -> tail done
    vmovsd  xmm3, [rsi + r9*8]          # L[i][j]
    vmulsd  xmm3, xmm3, [rdx + r9*8]    # * x[j]
    vaddsd  xmm2, xmm2, xmm3
    inc     r9
    jmp     .Ltail

.Lstore:
    vaddsd  xmm0, xmm0, xmm2            # combine vector and scalar parts
    vmovsd  [rcx + r8*8], xmm0          # y[i] = sum
    add     rsi, rax                    # advance to next row of L
    inc     r8
    cmp     r8, rdi
    jb      .Lrow

    vzeroupper
    ret
