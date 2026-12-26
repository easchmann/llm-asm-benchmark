    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    vzeroupper

    # rbx = m & -4 (vector loop count)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r9 = C pointer (will advance by n*8 per row)
    movq    %rdx, %r9

    # rdx = i (row index)
    xorl    %edx, %edx

.Lrow_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone

    # r8 = A + i*m*8
    movq    %rcx, %r8
    movq    %rdx, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r8

    # r11 = j (column index)
    xorl    %r11d, %r11d

.Lcol_loop:
    cmpq    %rdx, %r11
    jg      .Lnext_row

    # r10 = A + j*m*8
    movq    %rcx, %r10
    movq    %r11, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %r10

    # vector dot product accumulator
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

    cmpq    %rbx, %rax
    jae     .Lscalar_dot

.Lvec_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lvec_loop

    # Reduce ymm2 to scalar in xmm4
    vhaddpd %ymm2, %ymm2, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovapd %xmm3, %xmm4   # scalar dot product in xmm4 (low 64 bits)

.Lscalar_dot:
    # scalar tail
    movq    %rbx, %rax
.Lscalar_tail:
    cmpq    %rsi, %rax
    jae     .Lupdate_C

    movsd   (%r8,%rax,8), %xmm5
    mulsd   (%r10,%rax,8), %xmm5
    addsd   %xmm5, %xmm4
    incq    %rax
    jmp     .Lscalar_tail

.Lupdate_C:
    # C[i*n + j] = beta*C + alpha*d
    # r9 points to C + i*n*8, add j*8
    leaq    (%r9,%r11,8), %rax

    movsd   (%rax), %xmm6
    mulsd   %xmm1, %xmm6       # beta*C
    mulsd   %xmm0, %xmm4       # alpha*d
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rax)

    # advance row-j pointer for next j (though we recompute it each time)
    incq    %r11
    jmp     .Lcol_loop

.Lnext_row:
    # advance r9 by n*8
    leaq    (%r9,%rdi,8), %r9

    # i++
    incq    %rdx
    jmp     .Lrow_loop

.Ldone:
    popq    %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
