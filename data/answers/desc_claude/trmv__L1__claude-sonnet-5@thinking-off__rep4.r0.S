# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
#
# for each row i:
#   y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
#
# Register usage inside the function:
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y
#   r8  = i  (current row)
#   r9  = row pointer &L[i*n]
#   r10 = j loop counter
#   r11 = (i+1) number of elements in this row
#   rax = scratch (i*n)

.globl trmv
.type trmv,@function

trmv:
    testq   %rdi, %rdi
    jle     .Lfunc_done

    xorq    %r8, %r8              # i = 0

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Lfunc_done

    # compute row pointer: r9 = L + i*n*8
    movq    %r8, %rax
    imulq   %rdi, %rax            # rax = i*n
    leaq    (%rsi,%rax,8), %r9    # r9 = &L[i*n]

    leaq    1(%r8), %r11          # r11 = number of elements = i+1

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector (4 doubles)
    xorq    %r10, %r10            # j = 0

    movq    %r11, %rax
    andq    $-4, %rax             # rax = count rounded down to multiple of 4

.Lcol_vec_loop:
    cmpq    %rax, %r10
    jge     .Lcol_vec_done

    vmovupd (%r9,%r10,8), %ymm1      # L[i][j..j+3]
    vmovupd (%rdx,%r10,8), %ymm2     # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1*ymm2

    addq    $4, %r10
    jmp     .Lcol_vec_loop

.Lcol_vec_done:
    # horizontal sum of ymm0 into scalar xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0[0..1] = sum of halves
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = total sum

.Lcol_scalar_loop:
    cmpq    %r11, %r10
    jge     .Lrow_store

    vmovsd  (%r9,%r10,8), %xmm1
    vmovsd  (%rdx,%r10,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %r10
    jmp     .Lcol_scalar_loop

.Lrow_store:
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lrow_loop

.Lfunc_done:
    vzeroupper
    ret

.size trmv, .-trmv
