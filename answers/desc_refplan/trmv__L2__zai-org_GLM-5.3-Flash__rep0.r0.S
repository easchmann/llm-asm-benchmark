    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    # rax = 8*n = row stride of L in bytes
    mov     rax, rdi
    shl     rax, 3
    # r8 = row index i
    xor     r8, r8
.Lrow:
    # r10 = i + 1 (number of valid entries in this row)
    lea     r10, [r8 + 1]
    # r11 = (i+1) & ~3  (length of vector part, multiple of 4, <= i+1)
    mov     r11, r10
    and     r11, -4
    # ymm0 = accumulator
    vxorpd  ymm0, ymm0, ymm0
    # vector part: j = 0 .. r11-1, step 4
    xor     r9, r9
.Lvec:
    cmp     r9, r11
    jae     .Lvec_done
    vmovupd ymm1, [rsi + r9*8]
    vmulpd  ymm1, ymm1, [rdx + r9*8]
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 4
    jmp     .Lvec
.Lvec_done:
    # horizontal reduction of ymm0 (4 partial sums -> low lane of xmm0)
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    # scalar tail: j = r11 while j <= i
    # (r9 already equals r11 at this point)
.Lscal:
    cmp     r9, r8
    ja      .Lscal_done
    vmovsd  xmm1, [rsi + r9*8]
    vmulsd  xmm1, xmm1, [rdx + r9*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     r9
    jmp     .Lscal
.Lscal_done:
    # y[i] = sum
    vmovsd  [rcx], xmm0
    add     rcx, 8
    # advance L to next row, i++
    add     rsi, rax
    inc     r8
    cmp     r8, rdi
    jb      .Lrow
    vzeroupper
    ret
    .size   trmv, .-trmv
