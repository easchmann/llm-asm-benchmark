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

    # Save arguments and precompute row strides.
    movq    %rdi, %r14              # r14 = n
    movq    %rsi, %r15              # r15 = m
    movq    %rdx, %r12              # r12 = C
    movq    %rcx, %r13              # r13 = A

    movq    %r14, %rbp
    shlq    $3, %rbp                # rbp = 8*n, C row stride
    movq    %r15, %rbx
    shlq    $3, %rbx                # rbx = 8*m, A row stride

    movq    %r15, %rdi
    andq    $-4, %rdi               # rdi = m rounded down to multiple of 4

    xorl    %r8d, %r8d              # i = 0
    movq    %r13, %r9               # Ai = A
    movq    %r12, %r10              # Ci = C

.Louter_loop:
    leaq    1(%r8), %r11            # inner count = i + 1
    movq    %r13, %rdx              # Aj = A, row j = 0
    movq    %r10, %rcx              # destination = &C(i,0)

.Linner_loop:
    xorl    %eax, %eax              # k = 0
    vxorpd  %ymm2, %ymm2, %ymm2     # dot-product accumulator = 0

    cmpq    %rdi, %rax
    jae     .Lreduce

.Lvector_loop:
    vmovupd (%r9,%rax,8), %ymm3     # A(i,k:k+4)
    vmovupd (%rdx,%rax,8), %ymm4    # A(j,k:k+4)
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .Lvector_loop

.Lreduce:
    # Sum the four lanes of ymm2 into the low double of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    cmpq    %r15, %rax
    jae     .Lupdate_c

.Lscalar_tail:
    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  (%rdx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %r15, %rax
    jb      .Lscalar_tail

.Lupdate_c:
    # C(i,j) = alpha * dot + beta * C(i,j).
    vmulsd  %xmm2, %xmm0, %xmm2
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)

    addq    %rbx, %rdx              # Aj = next row of A
    addq    $8, %rcx                # next C element in this row
    decq    %r11
    jnz     .Linner_loop

    addq    %rbx, %r9               # Ai = row i+1 of A
    addq    %rbp, %r10              # Ci = row i+1 of C
    incq    %r8
    cmpq    %r14, %r8
    jb      .Louter_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
