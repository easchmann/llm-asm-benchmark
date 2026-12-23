    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    vzeroupper                 # clear upper AVX state

    # Save alpha and beta in xmm8/xmm9 (callee-saved) to keep them across loops
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Compute m & ~3 in rbx for vector count
    movq %rsi, %rbx
    andq $-4, %rbx             # rbx = m rounded down to multiple of 4

    # r9 = C (row pointer), rdx = i
    movq %rdx, %r9             # r9 = C
    xorl %edx, %edx            # i = 0

.Lrow_loop:
    cmpq %rdx, %rdi            # if i >= n, done
    jle .Ldone

    # r8 = A + i*m
    movq %rcx, %r8
    imulq %rsi, %rdx
    leaq (%rcx,%rdx,8), %r8    # r8 = row i of A
    xorl %edx, %edx            # restore i as register index

    # r11 = j
    xorl %r11d, %r11d

.Lcol_loop:
    cmpq %rdx, %r11            # if j > i, skip to next row
    jg .Lnext_row

    # r10 = A + j*m
    movq %rcx, %r10
    movq %r11, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r10   # r10 = row j of A

    # Vector dot product
    vxorpd %ymm2, %ymm2, %ymm2 # accumulator = 0
    xorl %eax, %eax            # k = 0

    cmpq %rbx, %rax
    jge .Lscalar_tail

.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_loop

    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2

.Lscalar_tail:
    cmpq %rsi, %rax
    jge .Lapply_beta

.Lscalar_loop:
    movsd (%r8,%rax,8), %xmm4
    mulsd (%r10,%rax,8), %xmm4
    addsd %xmm4, %xmm2
    incq %rax
    cmpq %rsi, %rax
    jl .Lscalar_loop

.Lapply_beta:
    # C[i][j] = beta * C[i][j] + alpha * dot
    movq %r9, %r10            # row pointer of C
    # Load C[i][j]
    movsd (%r10,%r11,8), %xmm4
    mulsd %xmm9, %xmm4        # beta * C
    mulsd %xmm8, %xmm2        # alpha * dot
    addsd %xmm2, %xmm4
    movsd %xmm4, (%r10,%r11,8)

    # Next j
    incq %r11
    jmp .Lcol_loop

.Lnext_row:
    # Advance C row pointer by 8*n
    movq %rdi, %rax
    shlq $3, %rax
    addq %rax, %r9

    # Advance row i pointer (r8 = A + i*m) by 8*m
    movq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r8

    # i++
    incq %rdx
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
    .size syrk, .-syrk
