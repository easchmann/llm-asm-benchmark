    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    subq    $48, %rsp

    # Local variables
    leaq    -8(%rbp), %rax
    movq    %rdi, (%rax)       # ni
    leaq    -16(%rbp), %rax
    movq    %rsi, (%rax)       # nj
    leaq    -24(%rbp), %rax
    movq    %rdx, (%rax)       # nk
    leaq    -32(%rbp), %rax
    movq    %rcx, (%rax)       # nl
    leaq    -40(%rbp), %rax
    movsd   %xmm8, (%rax)      # alpha
    leaq    -48(%rbp), %rax
    movsd   %xmm9, (%rax)      # beta
    leaq    -56(%rbp), %rax
    movq    48(%rbp), (%rax)   # tmp
    leaq    -64(%rbp), %rax
    movq    56(%rbp), (%rax)   # A
    leaq    -72(%rbp), %rax
    movq    64(%rbp), (%rax)   # B
    leaq    -80(%rbp), %rax
    movq    72(%rbp), (%rax)   # C
    leaq    -88(%rbp), %rax
    movq    80(%rbp), (%rax)   # D

    # Load to registers
    movq    -8(%rbp), %r12     # ni
    movq    -16(%rbp), %r13    # nj
    movq    -24(%rbp), %r14    # nk
    movq    -32(%rbp), %r15    # nl
    movq    -56(%rbp), %r10    # tmp
    movq    -64(%rbp), %r11    # A
    movq    -72(%rbp), %r8     # B
    movq    -80(%rbp), %r9     # C
    movq    -88(%rbp), %r14    # D (overwrites nk! Save nk first)
    
    # Fix: save nk to a different reg
    movq    -24(%rbp), %r14    # nk
    movq    -88(%rbp), %rax    # D
    movq    %rax, -96(%rbp)    # save D to stack

    # Phase 1
    xorl    %eax, %eax
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_end

    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    addq    %r10, %rcx         # &tmp[i][0]

    movq    %r14, %rdx
    imulq   %rax, %rdx
    shlq    $3, %rdx
    addq    %r11, %rdx         # &A[i][0]

    xorl    %esi, %esi
.Lp1_j:
    cmpq    %r13, %rsi
    jge     .Lp1_next_i

    xorpd   %xmm2, %xmm2
    xorl    %ecx, %ecx
.Lp1_k:
    cmpq    %r14, %rcx
    jge     .Lp1_k_end
    movsd   (%rdx,%rcx,8), %xmm3
    movq    %r13, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    leaq    (%rax,%rsi,8), %rax
    addq    %r8, %rax
    movsd   (%rax), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx
    jmp .Lp1_k
.Lp1_k_end:
    mulsd   -40(%rbp), %xmm2
    movsd   %xmm2, (%rcx,%rsi,8)

    addq    $1, %rsi
    jmp .Lp1_j
.Lp1_next_i:
    addq    $1, %rax
    jmp .Lp1_i
.Lp1_end:

    # Phase 2
    movq    -96(%rbp), %r14    # D
    xorl    %eax, %eax
.Lp2_i:
    cmpq    %r12, %rax
    jge     .Lp2_end

    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    addq    %r10, %rcx         # &tmp[i][0]

    movq    %r15, %rdx
    imulq   %rax, %rdx
    shlq    $3, %rdx
    addq    %r14, %rdx         # &D[i][0]

    xorl    %esi, %esi
.Lp2_j:
    cmpq    %r15, %rsi
    jge     .Lp2_next_i

    # D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    movsd   (%rdx,%rsi,8), %xmm2  # D[i][j]
    mulsd   -48(%rbp), %xmm2      # * beta

    xorpd   %xmm3, %xmm3          # accumulator for sum
    xorl    %ecx, %ecx
.Lp2_k:
    cmpq    %r13, %rcx
    jge     .Lp2_k_end
    movsd   (%rcx,%rcx,8), %xmm4  # tmp[i][k]
    movq    %r15, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    leaq    (%rax,%rsi,8), %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    addq    $1, %rcx
    jmp .Lp2_k
.Lp2_k_end:
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%rsi,8)

    addq    $1, %rsi
    jmp .Lp2_j
.Lp2_next_i:
    addq    $1, %rax
    jmp .Lp2_i
.Lp2_end:

    addq    $48, %rsp
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
