.text
.globl gesummv
.type gesummv, @function
gesummv:
    # rax = n rounded down to a multiple of four.
    movq    %rdi, %rax
    andq    $-4, %rax

    # r10 = row index i.  n is at least 1, so enter the row loop directly.
    xorl    %r10d, %r10d

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       # Accumulator for A.
    vxorpd  %ymm3, %ymm3, %ymm3       # Accumulator for B.
    xorl    %r11d, %r11d              # r11 = column index j.

.Lvector_test:
    cmpq    %rax, %r11
    jge     .Lvector_done

    vmovupd (%r8,%r11,8), %ymm4       # x[j..j+3]
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_test

.Lvector_done:
    # Reduce ymm2 to a scalar sum in the low element of xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce ymm3 to a scalar sum in the low element of xmm3.
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Lscalar_test:
    cmpq    %rdi, %r11
    jge     .Lrow_done

    vmovsd  (%r8,%r11,8), %xmm4       # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_test

.Lrow_done:
    vmovsd  %xmm2, (%rcx,%r10,8)      # tmp[i] = A row sum

    vmulsd  %xmm0, %xmm2, %xmm2       # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm3       # beta * B row sum
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)       # y[i]

    # Advance to the next rows of A and B; the stride is 8*n bytes.
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret
.size gesummv, .-gesummv

.section .note.GNU-stack,"",@progbits
