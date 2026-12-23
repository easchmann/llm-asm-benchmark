# trmv: y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y

    .text
    .globl trmv
    .type trmv, @function

trmv:
    xorl    %r8d, %r8d         # i = 0
    movq    %rsi, %r9          # r9 = pointer to current row of L (starts at row 0)

.outer_loop:
    cmpq    %rdi, %r8
    jge     .outer_done

    leaq    1(%r8), %r11       # limit = i + 1  (number of elements to sum for this row)
    xorq    %r10, %r10         # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator = 0

    movq    %r11, %rax
    subq    $3, %rax            # rax = limit - 3 ; loop while j < rax  (i.e. j+4 <= limit)

.vec_loop:
    cmpq    %rax, %r10
    jge     .vec_done
    vmovupd (%r9,%r10,8), %ymm1   # L[i][j..j+3]
    vmovupd (%rdx,%r10,8), %ymm2  # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .vec_loop

.vec_done:
    # horizontal-reduce ymm0 (4 doubles) down to a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # low lane of xmm0 now holds the partial sum

.scalar_loop:
    cmpq    %r11, %r10
    jge     .scalar_done
    vmovsd  (%r9,%r10,8), %xmm1     # L[i][j]
    vmovsd  (%rdx,%r10,8), %xmm2    # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .scalar_loop

.scalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
    leaq    (%r9,%rdi,8), %r9       # advance row pointer by n*8 bytes (next row)
    incq    %r8
    jmp     .outer_loop

.outer_done:
    vzeroupper
    ret

    .size trmv, .-trmv
