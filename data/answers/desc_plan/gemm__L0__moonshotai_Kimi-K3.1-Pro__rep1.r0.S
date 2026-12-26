    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve arguments in callee-saved registers.
    movq    %rdi, %r12              # rows remaining = ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # current C row
    movq    %r8,  %rbx              # current A row
    movq    %r9,  %rbp              # B base

    leaq    0(,%rsi,8), %r9         # S = 8*nj
    leaq    0(,%rdx,8), %r10        # SA = 8*nk

    movq    %rsi, %r11
    andq    $-4, %r11
    shlq    $3, %r11                # V = 8*(nj & ~3) = 32*floor(nj/4)

    vbroadcastsd %xmm1, %ymm2       # four copies of beta

.Lgemm_row:
    # Scale the current C row by beta.
    xorl    %eax, %eax

.Lgemm_scale_vector:
    cmpq    %r11, %rax
    jae     .Lgemm_scale_vector_done

    vmovupd (%r15,%rax), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rax)

    addq    $32, %rax
    jmp     .Lgemm_scale_vector

.Lgemm_scale_vector_done:
    movq    %r11, %rax

.Lgemm_scale_scalar:
    cmpq    %r9, %rax
    jae     .Lgemm_accumulate_init

    vmovsd  (%r15,%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%rax)

    addq    $8, %rax
    jmp     .Lgemm_scale_scalar

.Lgemm_accumulate_init:
    movq    %rbx, %rdx              # current A element
    movq    %rbp, %rsi              # current B row
    movq    %r14, %rdi              # k counter = nk

.Lgemm_k:
    # xmm5 = alpha * A[i,k], then broadcast it to four doubles.
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm6

    xorl    %eax, %eax

.Lgemm_accum_vector:
    cmpq    %r11, %rax
    jae     .Lgemm_accum_vector_done

    vmovupd (%rsi,%rax), %ymm3      # four B elements
    vmovupd (%r15,%rax), %ymm4      # four C elements
    vmulpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rax)

    addq    $32, %rax
    jmp     .Lgemm_accum_vector

.Lgemm_accum_vector_done:
    movq    %r11, %rax

.Lgemm_accum_scalar:
    cmpq    %r9, %rax
    jae     .Lgemm_k_done

    vmovsd  (%rsi,%rax), %xmm3
    vmovsd  (%r15,%rax), %xmm4
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax)

    addq    $8, %rax
    jmp     .Lgemm_accum_scalar

.Lgemm_k_done:
    addq    $8, %rdx                # next A element
    addq    %r9, %rsi               # next B row
    decq    %rdi
    jne     .Lgemm_k

    addq    %r9, %r15               # next C row
    addq    %r10, %rbx              # next A row
    decq    %r12
    jne     .Lgemm_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
