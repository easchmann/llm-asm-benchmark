.section .text
.globl trmv
.type trmv, @function
trmv:
    .cfi_startproc
    # void trmv(long n, const double *L, const double *x, double *y)
    # rdi = n, rsi = L, rdx = x, rcx = y

    testq   %rdi, %rdi
    jle     .Ldone

    # Precompute n*8 (row stride in bytes)
    movq    %rdi, %r10
    salq    $3, %r10            # r10 = n * 8

    xorl    %r8d, %r8d          # i = 0
    movq    %rsi, %r9           # row_ptr = L

.Louter_loop:
    # xmm3 = scalar accumulator (low 64 bits)
    vxorpd  %xmm3, %xmm3, %xmm3
    # ymm4 = vector accumulator
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rax, %rax          # byte offset = 0

    # Number of full 4-element vectors in this row: (i+1) >> 2
    movq    %r8, %r11
    incq    %r11
    shrq    $2, %r11            # r11 = vector_count
    testq   %r11, %r11
    jz      .Lhorizontal_sum

.Lvector_loop:
    vmovupd (%r9,%rax), %ymm0       # load 4 doubles from L row
    vmovupd (%rdx,%rax), %ymm1      # load 4 doubles from x
    vmulpd  %ymm1, %ymm0, %ymm0     # element-wise multiply
    vaddpd  %ymm0, %ymm4, %ymm4     # accumulate in ymm4
    addq    $32, %rax               # advance by 4*8 bytes
    decq    %r11
    jnz     .Lvector_loop

.Lhorizontal_sum:
    # Horizontal sum of ymm4 -> xmm4, add to scalar accumulator xmm3
    # ymm4 low 128 is in xmm4, high 128 extracted to xmm5
    vextractf128 $1, %ymm4, %xmm5
    vaddpd     %xmm5, %xmm4, %xmm4   # xmm4 = low128 + high128
    vshufpd    $0x01, %xmm4, %xmm4, %xmm5  # swap the two doubles
    vaddpd     %xmm5, %xmm4, %xmm4   # xmm4 = [sum, sum]
    vaddsd     %xmm4, %xmm3, %xmm3   # add sum to scalar accumulator

    # Scalar loop for remaining 1-3 elements
    movq    %r8, %r11
    salq    $3, %r11                  # r11 = i*8 (last valid byte offset)

.Lscalar_loop:
    cmpq    %r11, %rax
    ja      .Lscalar_done             # exit if offset > i*8
    vmovsd  (%r9,%rax), %xmm0       # load L[i][j]
    vmovsd  (%rdx,%rax), %xmm1      # load x[j]
    vmulsd  %xmm1, %xmm0, %xmm0       # multiply
    vaddsd  %xmm0, %xmm3, %xmm3       # accumulate
    addq    $8, %rax
    jmp     .Lscalar_loop

.Lscalar_done:
    # Store result y[i]
    vmovsd  %xmm3, (%rcx,%r8,8)

    # Advance to next row
    addq    %r10, %r9                 # row_ptr += n*8
    incq    %r8
    cmpq    %r8, %rdi
    jl      .Louter_loop

.Ldone:
    vzeroupper
    ret
    .cfi_endproc
.size trmv, .-trmv
