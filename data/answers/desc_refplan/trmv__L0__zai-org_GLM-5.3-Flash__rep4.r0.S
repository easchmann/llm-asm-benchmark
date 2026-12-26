# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0}^{i} L[i*n + j] * x[j], using only the lower
# triangle (j <= i) of the row-major matrix L.
#
# GNU assembler, AT&T syntax, System V x86-64.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # Arguments: n = rdi, L = rsi, x = rdx, y = rcx
    # Row index i = r8, column index j = r9,
    # r10 = i + 1 (number of valid columns in this row),
    # r11 = (i + 1) & -4  (count of columns handled by the vector loop),
    # rax = scratch byte offset (8 * j).
    # rsi walks the rows of L (advanced by 8*n per row via lea [rsi+rdi*8]),
    # rcx walks y (advanced by 8 per row).
    # xmm0/ymm0 accumulate, xmm1/xmm2 and ymm1 are temporaries.

    xor     r8d, r8d            # i = 0

.Lrow_loop:
    cmp     r8, rdi             # i < n ?
    jae     .Ldone

    lea     r10, [r8 + 1]       # r10 = i + 1 (valid columns: 0..i)
    mov     r11, r10
    and     r11, -4             # r11 = largest multiple of 4 <= i+1

    vxorpd  ymm0, ymm0, ymm0    # accumulator = 0
    xor     r9d, r9d            # j = 0

.Lvec_loop:
    cmp     r9, r11             # j < vector bound?
    jae     .Lvec_end
    mov     rax, r9
    shl     rax, 3              # rax = 8*j
    vmovupd ymm1, [rsi + rax]   # L[i*n + j .. j+3]
    vmulpd  ymm1, ymm1, [rdx + rax]   # * x[j .. j+3]
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 4
    jmp     .Lvec_loop

.Lvec_end:
    # Horizontal reduction of the four-lane accumulator.
    vhaddpd ymm0, ymm0, ymm0    # lanes: a0+a1, a2+a3, ...
    vhaddpd xmm0, xmm0, xmm0    # low lane = total

.Lscal_loop:
    cmp     r9, r10             # j <= i ?
    jae     .Lstore
    mov     rax, r9
    shl     rax, 3              # rax = 8*j
    vmovsd  xmm1, [rsi + rax]   # L[i*n + j]
    vmovsd  xmm2, [rdx + rax]   # x[j]
    vmulsd  xmm1, xmm1, xmm2
    vaddsd  xmm0, xmm0, xmm1
    inc     r9
    jmp     .Lscal_loop

.Lstore:
    vmovsd  [rcx], xmm0        # y[i] = sum
    add     rcx, 8             # advance y pointer
    lea     rsi, [rsi + rdi*8] # advance L row pointer by 8*n bytes
    inc     r8                 # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
