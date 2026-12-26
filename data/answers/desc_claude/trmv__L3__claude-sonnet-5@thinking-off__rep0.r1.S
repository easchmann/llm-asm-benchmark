.globl trmv
.text
.type trmv,@function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    pushq %r12

    testq %rdi, %rdi
    jle   .Ldone

    xorq  %r8, %r8          # r8 = i (row index)

.Lrow_loop:
    cmpq  %rdi, %r8
    jge   .Ldone

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator vector
    xorq  %r9, %r9               # j = 0

    # compute number of columns to sum = i+1
    leaq  1(%r8), %r10           # r10 = i+1

    # row pointer: L + i*n
    movq  %r8, %rax
    imulq %rdi, %rax
    leaq  (%rsi,%rax,8), %r11    # r11 = &L[i*n]

    movq  %r10, %r12
    andq  $-4, %r12              # r12 = number of elements rounded down to multiple of 4

.Lcol_loop4:
    cmpq  %r12, %r9
    jge   .Lcol_loop1_start

    vmovupd (%r11,%r9,8), %ymm1      # L[i, j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2      # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1*ymm2

    addq  $4, %r9
    jmp   .Lcol_loop4

.Lcol_loop1_start:
    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = sum

.Lcol_loop1:
    cmpq  %r10, %r9
    jge   .Lrow_done

    vmovsd (%r11,%r9,8), %xmm1
    vmovsd (%rdx,%r9,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq  %r9
    jmp   .Lcol_loop1

.Lrow_done:
    vmovsd %xmm0, (%rcx,%r8,8)

    incq  %r8
    jmp   .Lrow_loop

.Ldone:
    popq  %r12
    vzeroupper
    ret

.size trmv,.-trmv
