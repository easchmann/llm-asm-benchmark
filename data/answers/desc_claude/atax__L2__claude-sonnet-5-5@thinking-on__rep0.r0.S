    .text
    .globl atax
    .type atax, @function
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    # zero y
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.Lzero:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lzero

    movq    %rdx, %r11          # row pointer
    movq    %rsi, %r10
    andq    $-4, %r10           # n rounded down to multiple of 4

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    cmpq    %r10, %rax
    jge     .Ldot_vec_done
.Ldot_vec:
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Ldot_vec
.Ldot_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmpq    %rsi, %rax
    jge     .Ldot_done
.Ldot_tail:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9

    # y += tmp_i * row
    vbroadcastsd %xmm0, %ymm2
    xorq    %rax, %rax
    cmpq    %r10, %rax
    jge     .Lax_vec_done
.Lax_vec:
    vmulpd  (%r11,%rax,8), %ymm2, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lax_vec
.Lax_vec_done:
    cmpq    %rsi, %rax
    jge     .Lax_done
.Lax_tail:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lax_tail
.Lax_done:
    leaq    (%r11,%rsi,8), %r11
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
