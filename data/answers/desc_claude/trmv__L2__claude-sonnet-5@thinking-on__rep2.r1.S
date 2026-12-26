.globl trmv
.text
.p2align 4
trmv:
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Lret

    movq    %rdi, %r8      # r8 = n
    movq    %rsi, %r9      # r9 = row pointer into L (starts at L)
    movq    %rdx, %r10     # r10 = x
    movq    %rcx, %r11     # r11 = y

    leaq    (,%r8,8), %r13 # r13 = n*8 (row stride in bytes)

    xorq    %r12, %r12     # i = 0

.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Lret

    movq    %r12, %rcx
    incq    %rcx           # rcx = count = i+1  (number of valid entries in this row)

    xorq    %rax, %rax     # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %rcx, %rdx
    andq    $-4, %rdx      # rdx = count rounded down to multiple of 4

.Lvec_loop:
    cmpq    %rdx, %rax
    jge     .Lvec_done
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of the 4 partial sums

.Lscalar_loop:
    cmpq    %rcx, %rax
    jge     .Lrow_done
    vmovsd  (%r9,%rax,8), %xmm2
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar_loop

.Lrow_done:
    vmovsd  %xmm0, (%r11,%r12,8)   # y[i] = sum

    addq    %r13, %r9              # advance to next row of L
    incq    %r12                   # i++
    jmp     .Lrow_loop

.Lret:
    vzeroupper
    popq    %r13
    popq    %r12
    ret
