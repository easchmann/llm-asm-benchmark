    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rsi, %r8              # r8 = current row of L
    movq    %rdi, %r9
    salq    $3, %r9                # r9 = row stride in bytes
    xorl    %eax, %eax             # i = 0

.Lrow_loop:
    leaq    1(%rax), %r10          # r10 = number of terms = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator

    movq    %r10, %r11
    andq    $-4, %r11              # vectorized term count
    xorl    %esi, %esi             # j = 0

.Lvector_loop:
    cmpq    %r11, %rsi
    jge     .Lreduce

    vmovupd (%r8,%rsi,8), %ymm1
    vmulpd  (%rdx,%rsi,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rsi
    jmp     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # low double contains vector sum

.Lscalar_tail:
    cmpq    %r10, %rsi
    jge     .Lstore

    vmovsd  (%r8,%rsi,8), %xmm1
    vmulsd  (%rdx,%rsi,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rsi
    jmp     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx,%rax,8)   # y[i] = sum
    addq    %r9, %r8               # advance to next row of L
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
