    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=16(%rsp)
    movq    %rdi, %r12       # r12 = m
    movq    16(%rsp), %r14   # r14 = r
    movq    %rcx, %r13       # r13 = s base

    # r11 = m & -4
    movq    %r12, %r11
    andq    $-4, %r11

    # Clear s to zeros
    movq    %r13, %rax
    movq    %r11, %rcx
    cmpq    $0, %rcx
    je      .Lclear_s_done
.Lclear_s_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovups %xmm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    cmpq    $0, %rcx
    jne     .Lclear_s_loop
.Lclear_s_done:
    movq    %r12, %rcx
    subq    %r11, %rcx
    jz      .Lclear_s_all
.Lclear_s_scalar:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lclear_s_scalar
.Lclear_s_all:

.Lrow_loop:
    movsd   (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm3
    vxorpd  %xmm2, %xmm2, %xmm2

    movq    %r11, %rcx
    shrq    $2, %rcx
    movq    %rdx, %rax
    movq    %r9, %rdi
    movq    %r13, %rbx

    testq   %rcx, %rcx
    je      .Lrow_scalar

.Lrow_vec_loop:
    vmovups (%rax), %ymm4
    vmovups (%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm2
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovups (%rbx), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%rbx)
    addq    $32, %rax
    addq    $32, %rdi
    addq    $32, %rbx
    decq    %rcx
    jnz     .Lrow_vec_loop

.Lrow_scalar:
    movq    %r12, %rcx
    subq    %r11, %rcx
    jz      .Lrow_scalar_done

.Lrow_scalar_loop:
    movsd   (%rax), %xmm4
    movsd   (%rdi), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    movsd   (%rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    movsd   (%rbx), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, (%rbx)
    addq    $8, %rax
    addq    $8, %rdi
    addq    $8, %rbx
    decq    %rcx
    jnz     .Lrow_scalar_loop

.Lrow_scalar_done:
    # Reduce ymm2 to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    # Add the two double-precision values in xmm2
    movhlps %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    movsd   %xmm2, (%r8)

    movq    %r12, %rcx
    imulq   $8, %rcx
    addq    %rcx, %rdx
    addq    $8, %r14
    addq    $8, %r8
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
