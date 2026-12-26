    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    movq    %r9, %r12              # B base
    movq    %rsi, %rbx
    shlq    $3, %rbx               # row stride in bytes (nj*8)
.Li:
    xorq    %rax, %rax
.Ls:                               # C[i][j] *= beta
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .Ls
    xorq    %r10, %r10             # k
    movq    %r12, %r11             # pointer to B row k
.Lk:
    movsd   (%r8,%r10,8), %xmm2
    mulsd   %xmm0, %xmm2           # alpha * A[i][k]
    xorq    %rax, %rax
.Lj:
    movsd   (%r11,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%rcx,%rax,8), %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .Lj
    addq    %rbx, %r11
    incq    %r10
    cmpq    %rdx, %r10
    jne     .Lk
    addq    %rbx, %rcx             # next C row
    leaq    (%r8,%rdx,8), %r8      # next A row
    decq    %rdi
    jnz     .Li
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
