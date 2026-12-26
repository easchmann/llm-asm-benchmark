    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved integer registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save callee-saved floating-point registers (XMM6-XMM11)
    subq    $64, %rsp
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    subq    $32, %rsp
    movaps  %xmm10, 0(%rsp)
    movaps  %xmm11, 16(%rsp)

    # Copy arguments to callee-saved registers
    movq    %rdi, %rbp          # rbp = ni
    movq    %rsi, %rbx          # rbx = nj
    movq    %rdx, %r12          # r12 = nk
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta

    # Outer loop over i (rdi = 0 .. ni-1)
    xorq    %rdi, %rdi
.Louter_i:
    cmpq    %rbp, %rdi
    jge     .Lend_gemm

    # Compute C row base: r13 = C + i*nj*8
    movq    %rdi, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    leaq    (%rcx,%rax), %r13

    # Compute A row base: r14 = A + i*nk*8
    movq    %rdi, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %r14

    # Beta scaling of C row (vectorized by 4)
    vbroadcastsd %xmm9, %ymm10
    xorq    %rax, %rax
    movq    %r13, %r10
.Lbeta4:
    leaq    4(%rax), %r11
    cmpq    %rbx, %r11
    jg      .Lbeta_scalar
    vmovupd (%r10), %ymm2
    vmulpd  %ymm10, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    addq    $32, %r10
    addq    $4, %rax
    jmp     .Lbeta4
.Lbeta_scalar:
    cmpq    %rbx, %rax
    jge     .Lbeta_done
    movsd   (%r10), %xmm2
    mulsd   %xmm9, %xmm2
    movsd   %xmm2, (%r10)
    addq    $8, %r10
    incq    %rax
    jmp     .Lbeta_scalar
.Lbeta_done:

    # K loop (rdx = 0 .. nk-1)
    xorq    %rdx, %rdx
    movq    %r9, %r15           # r15 = B row 0
.Lk_loop:
    cmpq    %r12, %rdx
    jge     .Lk_done

    # Load a = A[i][k], compute prod = alpha * a
    movsd   (%r14), %xmm2
    mulsd   %xmm8, %xmm2        # xmm2 = prod
    vbroadcastsd %xmm2, %ymm11

    # Inner j loop
    xorq    %rax, %rax
    movq    %r13, %r10          # C pointer
    movq    %r15, %r11          # B pointer
.Lj4:
    leaq    4(%rax), %rcx
    cmpq    %rbx, %rcx
    jg      .Lj_scalar
    vmovupd (%r11), %ymm3
    vmulpd  %ymm11, %ymm3, %ymm3
    vmovupd (%r10), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq    $32, %r10
    addq    $32, %r11
    addq    $4, %rax
    jmp     .Lj4
.Lj_scalar:
    cmpq    %rbx, %rax
    jge     .Lj_done
    movsd   (%r11), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r10), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r10)
    addq    $8, %r10
    addq    $8, %r11
    incq    %rax
    jmp     .Lj_scalar
.Lj_done:

    # Advance A pointer by one double, B pointer by nj*8
    addq    $8, %r14
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    # Next i
    incq    %rdi
    jmp     .Louter_i

.Lend_gemm:
    # Restore floating-point registers
    movaps  0(%rsp), %xmm10
    movaps  16(%rsp), %xmm11
    addq    $32, %rsp
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    addq    $64, %rsp

    # Restore integer registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemm, .-gemm
