# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, L lower triangular n x n, row-major, entries above diagonal ignored.
# GNU assembler, AT&T syntax, System V AMD64.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # rax = 8*n (row stride), r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & ~3
    lea     rax, [rdi*8]            # 8*n
    xor     r8d, r8d                # i = 0

.Lrow_loop:
    cmp     r8, rdi
    jge     .Ldone

    mov     r10, r8
    inc     r10                     # r10 = i + 1
    mov     r11, r10
    and     r11, -4                 # r11 = (i+1) & ~3, vector part bound

    vpxor   xmm0, xmm0, xmm0        # accumulator = 0 (all 256 bits)

    # ---- vector part: j in [0, r11), 4 doubles at a time ----
    xor     r9d, r9d                # j = 0
.Lvec_loop:
    cmp     r9, r11
    jge     .Ltail
    vmovupd ymm1, [rsi + r9*8]      # L[i][j..j+3]
    vmulpd  ymm1, ymm1, [rdx + r9*8] # * x[j..j+3]
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 4
    jmp     .Lvec_loop

    # ---- scalar part: j in [r11, i] ----
.Ltail:
    mov     r9, r11
.Lscal_loop:
    cmp     r9, r8
    jg      .Lreduce
    vmovsd  xmm1, [rsi + r9*8]      # L[i][j]
    vmulsd  xmm1, xmm1, [rdx + r9*8]
    vaddsd  xmm0, xmm0, xmm1
    inc     r9
    jmp     .Lscal_loop

    # ---- horizontal sum of the 4 accumulator lanes ----
.Lreduce:
    vextractf128 xmm1, ymm0, 1      # high 2 lanes
    vaddpd  xmm0, xmm0, xmm1        # {a0+a2, a1+a3}
    vhaddpd xmm0, xmm0, xmm0        # low half = full sum
    vmovsd  [rcx + r8*8], xmm0      # y[i] = sum

    add     rsi, rax                # advance to next row of L
    inc     r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
