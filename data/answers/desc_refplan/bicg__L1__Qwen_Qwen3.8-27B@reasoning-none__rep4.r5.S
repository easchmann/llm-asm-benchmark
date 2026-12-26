    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # System V: m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r=[rsp]
    movq    %rdi, %r12       # r12 = m
    movq    %rsi, %r14       # r14 = n (row counter)
    movq    %rcx, %r13       # r13 = s base
    movq    (%rsp), %r11     # r11 = r pointer

    # r15 = m & -4
    movq    %r12, %r15
    andq    $-4, %r15

    # Clear s to zeros
    movq    %r13, %rax
    movq    %r15, %rcx
    testq   %rcx, %rcx
    je      .Lclear_s_done
.Lclear_s_loop:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovups %xmm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    testq   %rcx, %rcx
    jne     .Lclear_s_loop
.Lclear_s_done:
    movq    %r12, %rcx
    subq    %r15, %rcx
    testq   %rcx, %rcx
    jz      .Lclear_s_all
.Lclear_s_scalar:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lclear_s_scalar
.Lclear_s_all:

.Lrow_loop:
    # r14 = remaining rows, rdx = A row start, r11 = r pointer, r8 = q pointer
    movsd   (%r11), %xmm0
    vbroadcastsd %xmm0, %ymm3
    vxorpd  %xmm2, %xmm2, %xmm2

    # Vector part
    movq    %r15, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lrow_scalar
.Lrow_vec_loop:
    # a = A[i][j..j+3], p = p[j..j+3]
    vmovups (%rdx), %ymm4
    vmovups (%r9), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovups (%r13, %rax, 1), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%r13, %rax, 1)
    # Advance
    addq    $32, %rdx
    addq    $32, %r9
    addq    $32, %rax
    decq    %rcx
    jnz     .Lrow_vec_loop
    # r13 is s base; after vector part, rax = r15*8, so s pointer would be r13 + rax

.Lrow_scalar:
    movq    %r12, %rcx
    subq    %r15, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_scalar_done

    # After vector part, rdx has advanced by r15*8, r9 by r15*8, rax = r15*8
    # For scalar tail, continue from there
.Lrow_scalar_loop:
    # sum += A[i][j] * p[j]
    movsd   (%rdx), %xmm4
    movsd   (%r9), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # s[j] += r[i] * A[i][j]
    movsd   (%r13, %rax, 1), %xmm5
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, (%r13, %rax, 1)
    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rax
    decq    %rcx
    jnz     .Lrow_scalar_loop

.Lrow_scalar_done:
    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    # Add the two double-precision values in xmm2
    movhlps %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    movsd   %xmm2, (%r8)

    # Advance to next row
    addq    $8, %r11
    addq    $8, %r8
    imulq   %r12, %rax, %rax
    addq    %rax, %rdx
    decq    %r14
    jnz     .Lrow_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
