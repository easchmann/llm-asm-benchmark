# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower triangular (row-major, only j <= i used).
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX (256-bit) with separate multiply and add.

    .text
    .globl trmv
    .type   trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     rax, rdi
    shl     rax, 3              # rax = 8*n : row stride in bytes
    xor     r8d, r8d            # r8 = i (row index)

.Lrow_loop:
    cmp     r8, rdi
    jge     .Ldone

    lea     r10, [r8 + 1]       # r10 = i + 1 (entries used in this row)
    mov     r11, r10
    and     r11, -4             # r11 = (i+1) & -4 : vectorizable count

    vxorpd  ymm0, ymm0, ymm0    # accumulator
    xor     r9d, r9d            # r9 = j

.Lvec_loop:
    cmp     r9, r11
    jge     .Lreduce
    vmovupd ymm1, [rsi + r9*8]      # L[i][j..j+3]
    vmovupd ymm2, [rdx + r9*8]      # x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 4
    jmp     .Lvec_loop

.Lreduce:
    # reduce the four-lane partial sums to a scalar in xmm0 lane 0
    vextractf128 xmm1, ymm0, $1
    vaddpd   xmm0, xmm0, xmm1
    vhaddpd  xmm0, xmm0, xmm0      # lane0 = total

    # scalar tail: j from r11 while j <= i
    vxorpd  xmm2, xmm2, xmm2
    mov     r9, r11

.Lscalar_loop:
    cmp     r9, r10
    jge     .Lstore
    vmovsd  xmm1, [rsi + r9*8]      # L[i][j]
    vmulsd  xmm1, xmm1, [rdx + r9*8]
    vaddsd  xmm2, xmm2, xmm1
    inc     r9
    jmp     .Lscalar_loop

.Lstore:
    vaddsd  xmm0, xmm0, xmm2
    vmovsd  [rcx + r8*8], xmm0      # y[i] = sum

    inc     r8
    add     rsi, rax                # advance row pointer by 8*n bytes
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   trmv, . - trmv
