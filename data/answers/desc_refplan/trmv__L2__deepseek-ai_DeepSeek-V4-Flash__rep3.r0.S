.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    # No stack usage needed — all caller-saved registers used.
    xorl    %r8d, %r8d              # i = 0

row_loop:
    cmpq    %rdi, %r8               # if (i >= n) done
    jge     .done

    # r10 = i + 1
    leaq    1(%r8), %r10
    # r11 = (i+1) & -4  (multiple of 4 <= i+1)
    movq    %r10, %r11
    andq    $-4, %r11

    vxorpd  %ymm0, %ymm0, %ymm0    # sum = 0

    # Vector part: j = 0..r11-1 step 4
    xorl    %r9d, %r9d              # j = 0
    testq   %r11, %r11
    je      .scalar_start

vec_loop:
    # Load L[i][j..j+3] from current row pointer (rsi)
    vmovupd (%rsi,%r9,8), %ymm1
    # Load x[j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r9
    cmpq    %r11, %r9
    jl      vec_loop

    # Reduce vector to scalar: horizontal sum
    vperm2f128 $1, %ymm0, %ymm0, %ymm1   # high 128 -> low
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovddup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0          # xmm0 now = total sum

.scalar_start:
    # Scalar tail: j from r11 to i
    cmpq    %r8, %r11
    jg      .store_result                # if r11 > i, no scalars

    vmovddup %xmm0, %xmm0                # broadcast scalar sum to all lanes? no, just keep xmm0 as sum
    # We'll accumulate scalar into xmm0 low double.

scalar_loop:
    movsd   (%rsi,%r9,8), %xmm1         # L[i][j]
    mulsd   (%rdx,%r9,8), %xmm1         # * x[j]
    addsd   %xmm1, %xmm0                 # sum += ...
    incq    %r9
    cmpq    %r8, %r9
    jle     scalar_loop

.store_result:
    # y[i] = sum (low double of xmm0)
    movsd   %xmm0, (%rcx,%r8,8)

    # Advance row pointer by 8*n
    leaq    (%rsi,%rdi,8), %rsi
    incq    %r8
    jmp     row_loop

.done:
    vzeroupper
    ret
