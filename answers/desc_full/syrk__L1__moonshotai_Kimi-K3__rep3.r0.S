    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = m
    movq    %rdx, %r13          # r13 = C
    movq    %rcx, %r14          # r14 = A

    movq    %r12, %r11
    shlq    $3, %r11            # r11 = m * sizeof(double)

    xorq    %r15, %r15          # i = 0
    movq    %r14, %r8           # r8 = A_i
    movq    %r13, %r9           # r9 = C_i

.Lrow_loop:
    xorq    %rbp, %rbp          # j = 0
    movq    %r14, %r10          # r10 = A_j

.Lcolumn_loop:
    movq    %r8,  %rax
    movq    %r10, %rdx
    movq    %r12, %rcx          # remaining k

    vxorpd  %ymm2, %ymm2, %ymm2 # vector dot-product accumulator

    cmpq    $4, %rcx
    jb      .Ldot_reduce

.Ldot_vector:
    vmovupd (%rax), %ymm3
    vmulpd  (%rdx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %rdx
    subq    $4,  %rcx

    cmpq    $4, %rcx
    jae     .Ldot_vector

.Ldot_reduce:
    # Reduce the four accumulated lanes to xmm3[0].
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    testq   %rcx, %rcx
    jz      .Ldot_done

.Ldot_tail:
    vmovsd  (%rax), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ldot_tail

.Ldot_done:
    # C[i][j] = beta * C[i][j] + alpha * dot
    vmulsd  (%r9,%rbp,8), %xmm1, %xmm4
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%rbp,8)

    incq    %rbp                # ++j
    addq    %r11, %r10          # A_j advances by one row
    cmpq    %r15, %rbp
    jle     .Lcolumn_loop       # while j <= i

    incq    %r15                # ++i
    addq    %r11, %r8           # A_i advances by one row

    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r9           # C_i advances by one row

    cmpq    %rbx, %r15
    jl      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
