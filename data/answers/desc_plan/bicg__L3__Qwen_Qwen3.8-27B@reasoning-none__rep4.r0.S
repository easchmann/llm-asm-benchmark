/* bicg: s = A^T * r, q = A * p */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    movq    8(%rsp), %r15       # r
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # s  
    movq    %r9,  %r14          # p
    movq    %r8,  %rbx          # q

    # Zero s[0..m-1]
    vpxor   %xmm0, %xmm0
    movq    %rdi, %rax
    testq   %rax, %rax
    jle     .Lzero_done
.Lzero_loop:
    movsd   %xmm0, (%r13)
    addq    $8, %r13
    decq    %rax
    jnz     .Lzero_loop
.Lzero_done:
    movq    %rcx, %r13

    # Outer loop
    xorl    %eax, %eax          # i = 0
.Louter_cmp:
    cmpq    %rsi, %rax
    je      .Ldone
.Louter_loop:
    # Save i in %r12 temporarily? No, r12 is A.
    # Use stack to save i
    subq    $16, %rsp
    movq    %rax, (%rsp)        # Save i

    # row_base = A + i*m
    movq    %rax, %rcx
    imulq   %rdi, %rcx
    addq    %r12, %rcx

    # r_val = r[i]
    leaq    (%r15, %rax, 8), %rdx
    movsd   (%rdx), %xmm1

    # dot = 0
    vpxor   %xmm0, %xmm0

    # Inner loop: j = 0 to m-1
    movq    %rdi, %r8
.Linner_cmp:
    cmpq    $0, %r8
    je      .Linner_done
.Linner_loop:
    # a = row_base[j]
    leaq    (%rcx, %r8, 8), %rax
    movsd   (%rax), %xmm2

    # p_j = p[j]
    leaq    (%r14, %r8, 8), %rax
    movsd   (%rax), %xmm3

    # s_j = s[j]
    leaq    (%r13, %r8, 8), %rax
    movsd   (%rax), %xmm4

    # s[j] += a * r_val
    vmulsd  %xmm1, %xmm2
    vaddsd  %xmm4, %xmm2
    leaq    (%r13, %r8, 8), %rax
    movsd   %xmm2, (%rax)

    # dot += a * p_j
    vmulsd  %xmm3, %xmm2        # xmm2 was a*r_val, need a*p_j
    # Reload a:
    leaq    (%rcx, %r8, 8), %rax
    movsd   (%rax), %xmm5
    vmulsd  %xmm3, %xmm5
    vaddsd  %xmm5, %xmm0

    decq    %r8
    jmp     .Linner_cmp
.Linner_done:
    # q[i] = dot
    movq    (%rsp), %rax        # Restore i
    leaq    (%rbx, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    addq    $16, %rsp           # Pop saved i
    incq    %rax
    jmp     .Louter_cmp

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
