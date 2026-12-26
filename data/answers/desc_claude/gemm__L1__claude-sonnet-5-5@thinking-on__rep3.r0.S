    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    vbroadcastsd %xmm1, %ymm1        # beta
    leaq    -3(%rsi), %rbx           # vector loop limit: j < nj-3
.Lrow:
    # scale row of C by beta
    xorl    %r11d, %r11d
.Lsc_v:
    cmpq    %rbx, %r11
    jge     .Lsc_t
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lsc_v
.Lsc_t:
    cmpq    %rsi, %r11
    jge     .Lsc_done
    vmovsd  (%rcx,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lsc_t
.Lsc_done:
    xorl    %r10d, %r10d
    movq    %r9, %rax
.Lk:
    vmovsd  (%r8,%r10,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3      # alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3
    xorl    %r11d, %r11d
.Lj_v:
    cmpq    %rbx, %r11
    jge     .Lj_t
    vmulpd  (%rax,%r11,8), %ymm3, %ymm4
    vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lj_v
.Lj_t:
    cmpq    %rsi, %r11
    jge     .Lj_done
    vmulsd  (%rax,%r11,8), %xmm3, %xmm4
    vaddsd  (%rcx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lj_t
.Lj_done:
    leaq    (%rax,%rsi,8), %rax
    incq    %r10
    cmpq    %rdx, %r10
    jl      .Lk
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Lrow
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
