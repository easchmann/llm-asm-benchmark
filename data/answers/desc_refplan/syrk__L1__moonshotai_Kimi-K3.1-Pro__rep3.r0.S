.text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx

    # rbx = largest multiple of 4 not exceeding m.
    movq    %rsi, %rbx
    andq    $-4, %rbx

    movq    %rdx, %r9           # r9 = current row of C
    xorl    %edx, %edx          # rdx = i = 0
    movq    %rcx, %r8           # r8 = A row i

.Lrow_loop:
    cmpq    %rdi, %rdx
    jge     .Ldone

    movq    %rcx, %r10          # r10 = A row j, initially A row 0
    xorl    %r11d, %r11d        # r11 = j = 0

.Lcolumn_loop:
    vxorpd  %ymm2, %ymm2, %ymm2 # four-lane dot-product accumulator
    xorl    %eax, %eax          # rax = k = 0

.Lvector_loop:
    cmpq    %rbx, %rax
    jge     .Lreduce

    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lvector_loop

.Lreduce:
    # Reduce ymm2 to one scalar in the low element of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lscalar_tail:
    cmpq    %rsi, %rax
    jge     .Lstore

    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lscalar_tail

.Lstore:
    # C[i][j] = beta * C[i][j] + alpha * dot_product.
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10 # advance to A row j+1
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcolumn_loop       # continue while j <= i

    leaq    (%r9,%rdi,8), %r9   # advance to C row i+1
    leaq    (%r8,%rsi,8), %r8   # advance to A row i+1
    incq    %rdx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
.size syrk, .-syrk

.section .note.GNU-stack,"",@progbits
