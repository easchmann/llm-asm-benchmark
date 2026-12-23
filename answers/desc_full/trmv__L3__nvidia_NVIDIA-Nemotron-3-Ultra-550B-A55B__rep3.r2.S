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
    # Vector accumulator for dot product
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax          # byte offset = 0

    # Number of full 4-element vectors in this row: (i+1) >> 2
    movq    %r8, %r11
    incq    %r11
    shrq    $2, %r11
    testq   %r11, %r11
    jz      .Lscalar_setup

.Lvector_loop:
    vmovupd (%r9,%rax), %ymm0       # load 4 doubles from L row
    vmovupd (%rdx,%rax), %ymm1      # load 4 doubles from x
    vmulpd  %ymm1, %ymm0, %ymm0       # element-wise multiply
    vaddpd  %ymm0, %ymm3, %ymm3       # accumulate
    addq    $32, %rax                 # advance by 4*8 bytes
    decq    %r11
    jnz     .Lvector_loop

.Lscalar_setup:
    # Horizontal sum of ymm3 (4 doubles) -> xmm3 (low 64 bits)
    vextractf128 $1, %ymm3, %xmm4     # xmm4 = high 128 bits (d3,d2)
    vaddpd     %xmm4, %xmm3, %xmm3    # xmm3 = [d1+d3, d0+d2]
    vshufpd    $0x01, %xmm3, %xmm3, %xmm4  # xmm4 = [d0+d2, d1+d3] (swapped)
    vaddpd     %xmm4, %xmm3, %xmm3    # xmm3 = [sum, sum]
    # Now xmm3 low 64 bits = sum of vector chunks. Use xmm3 for scalar accumulation.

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
