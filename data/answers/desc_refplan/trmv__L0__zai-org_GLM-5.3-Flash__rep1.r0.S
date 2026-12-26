# void trmv(long n, const double *L, const double *x, double *y)
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j], lower triangle, row-major.

    .text
    .globl trmv
    .type  trmv, @function

# System V: rdi = n, rsi = L, rdx = x, rcx = y
# Register usage:
#   rbx = n (callee-saved, saved/restored)
#   rdi = row stride in bytes (8*n)
#   r8  = row index i
#   r9  = column index j
#   r10 = i + 1 (number of valid entries in row)
#   r11 = (i+1) & ~3 (count for the vector part)
#   rsi = pointer to start of current row of L
#   ymm0 = accumulator, ymm1/ymm2 + xmm1 = temporaries
trmv:
    push  rbx

    mov   rbx, rdi                  # rbx = n
    lea   rdi, [rdi*8]              # rdi = 8*n (row stride in bytes)
    xor   r8d, r8d                  # i = 0

.Louter:
    lea   r10, [r8+1]               # r10 = i + 1
    mov   r11, r10
    and   r11, -4                   # r11 = (i+1) rounded down to multiple of 4

    vpxor xmm0, xmm0, xmm0          # zero accumulator (all 256 bits)
    xor   r9d, r9d                  # j = 0

    # Vector part: j = 0 .. r11-1, 4 columns at a time
.Lvec:
    cmp   r9, r11
    jae   .Lreduce
    vmovupd ymm1, [rsi + r9*8]      # L[i][j..j+3]
    vmovupd ymm2, [rdx + r9*8]      # x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add   r9, 4
    jmp   .Lvec

    # Reduce 4-lane accumulator to scalar
.Lreduce:
    vextractf128 xmm1, ymm0, 1      # xmm1 = {s2, s3}
    vaddpd xmm0, xmm0, xmm1         # xmm0 = {s0, s1, s2, s3} (128-bit: {s0+s2, s1+s3})
    vhaddpd xmm0, xmm0, xmm0        # xmm0 = {s0+s2, s1+s3} pairs
    vhaddpd xmm0, xmm0, xmm0        # xmm0 = total in both lanes

    # Scalar tail: j = r11 .. i
.Ltail:
    cmp   r9, r10
    jae   .Lstore
    vmovsd xmm1, [rdx + r9*8]       # x[j]
    vmulsd xmm1, xmm1, [rsi + r9*8] # * L[i][j]
    vaddsd xmm0, xmm0, xmm1
    inc   r9
    jmp   .Ltail

.Lstore:
    vmovsd [rcx + r8*8], xmm0       # y[i] = sum
    add   rsi, rdi                   # advance row pointer by 8*n
    inc   r8
    cmp   r8, rbx
    jb    .Louter

    vzeroupper
    pop   rbx
    ret

    .size trmv, .-trmv
