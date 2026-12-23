    .text
    .globl gemm
    .type gemm, @function
# rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta rcx=C r8=A r9=B
gemm:
.Li:
    xorq    %r10, %r10
.Lscale:
    movsd   (%rcx,%r10,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jne     .Lscale
    xorq    %r11, %r11
    movq    %r9, %rax
.Lk:
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    xorq    %r10, %r10
.Lj:
    movsd   (%rax,%r10,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%rcx,%r10,8), %xmm3
    movsd   %xmm3, (%rcx,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jne     .Lj
    leaq    (%rax,%rsi,8), %rax
    incq    %r11
    cmpq    %rdx, %r11
    jne     .Lk
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jne     .Li
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
