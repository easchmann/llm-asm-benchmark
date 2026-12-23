    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Broadcast alpha and beta.  Their scalar copies remain in xmm3/xmm2.
    vbroadcastsd %xmm0, %ymm3
    vbroadcastsd %xmm1, %ymm2

    movq    %rcx, %r11              # Current C row
    movq    %r8, %r12               # Current element of A

    movq    %rsi, %r13
    shlq    $3, %r13                # Row size in bytes: nj * 8

    movq    %rsi, %r15
    andq    $-4, %r15               # Number of elements handled by vectors

.Lrow_loop:
    # Scale the current C row by beta.
    xorl    %eax, %eax              # j

.Lscale_vector_loop:
    cmpq    %r15, %rax
    jae     .Lscale_scalar_loop
    vmulpd  (%r11,%rax,8), %ymm2, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vector_loop

.Lscale_scalar_loop:
    cmpq    %rsi, %rax
    jae     .Lscale_done
    vmulsd  (%r11,%rax,8), %xmm2, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar_loop

.Lscale_done:
    movq    %r9, %rbx               # B row for k = 0
    movq    %rdx, %r14              # k count

.Lk_loop:
    # Compute alpha * A[i,k] once for this iteration.
    vmovsd  (%r12), %xmm4
    addq    $8, %r12
    vmulsd  %xmm3, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4

    xorl    %eax, %eax              # j

.Lupdate_vector_loop:
    cmpq    %r15, %rax
    jae     .Lupdate_scalar_loop
    vmulpd  (%rbx,%rax,8), %ymm4, %ymm5
    vaddpd  (%r11,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lupdate_vector_loop

.Lupdate_scalar_loop:
    cmpq    %rsi, %rax
    jae     .Lupdate_done
    vmovsd  (%rbx,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%r11,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .Lupdate_scalar_loop

.Lupdate_done:
    addq    %r13, %rbx              # Advance to B row k + 1
    decq    %r14
    jne     .Lk_loop

    addq    %r13, %r11              # Advance to C row i + 1
    decq    %rdi
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
