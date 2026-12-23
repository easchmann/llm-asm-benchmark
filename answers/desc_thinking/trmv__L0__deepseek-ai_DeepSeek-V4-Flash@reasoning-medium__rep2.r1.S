.text
.globl trmv
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    movq %rsi, %r10          # r10 = L base
    movq %rdx, %r11          # r11 = x base
    xorq %r8, %r8            # i = 0

outer_loop:
    cmpq %rdi, %r8
    jge done

    # row_ptr = L + i * n * 8
    movq %r8, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    leaq (%r10,%rax), %rdx   # rdx = row_ptr

    xorpd %xmm0, %xmm0       # scalar accumulator = 0

    # Check if we can use vector chunks (i + 1 >= 4)
    leaq 1(%r8), %rax
    cmpq $4, %rax
    jl scalar_all

    # Vector loop setup
    vxorpd %ymm3, %ymm3, %ymm3
    xorq %r9, %r9            # j = 0

vector_loop:
    # while (j <= i - 3)
    movq %r8, %rax
    subq $3, %rax
    cmpq %r9, %rax
    jl vector_done

    # load 4 L elements: L[i*n + j .. i*n+j+3]
    leaq (%rdx,%r9,8), %rsi
    vmovupd (%rsi), %ymm1
    # load 4 x elements: x[j .. j+3]
    leaq (%r11,%r9,8), %rsi
    vmovupd (%rsi), %ymm2

    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm3, %ymm3

    addq $4, %r9
    jmp vector_loop

vector_done:
    # Reduce ymm3 (4 sums) into xmm0
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm3, %xmm4, %xmm3   # xmm3 = [sum0+sum2, sum1+sum3]
    vhaddpd %xmm3, %xmm3, %xmm3  # both lanes contain total sum
    addsd %xmm3, %xmm0

    jmp scalar_tail

scalar_all:
    xorq %r9, %r9            # j = 0

scalar_tail:
    cmpq %r8, %r9
    jg inner_done

    # L[i*n + j]
    leaq (%rdx,%r9,8), %rsi
    movsd (%rsi), %xmm1
    # x[j]
    leaq (%r11,%r9,8), %rsi
    movsd (%rsi), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r9
    jmp scalar_tail

inner_done:
    # y[i] = scalar sum
    leaq (%rcx,%r8,8), %rsi
    movsd %xmm0, (%rsi)

    incq %r8
    jmp outer_loop

done:
    vzeroupper
    ret
