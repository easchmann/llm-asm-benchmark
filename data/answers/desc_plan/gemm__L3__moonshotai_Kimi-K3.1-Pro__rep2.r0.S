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

    # Save arguments and precompute strides/loop bounds.
    movq    %rdi, %r12              # Rows remaining: ni
    leaq    0(,%rsi,8), %r13        # nj_bytes = 8 * nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # Current C row
    movq    %r8, %rbx               # Current A row
    movq    %r9, %rbp               # Original B base pointer
    leaq    0(,%rdx,8), %r11        # nk_bytes = 8 * nk

    movq    %rsi, %r10
    andq    $-4, %r10                # 4 * floor(nj / 4)
    salq    $3, %r10                 # Vector limit in bytes

    vbroadcastsd %xmm1, %ymm5        # Four copies of beta

.Lrow_loop:
    # Scale the current C row by beta.
    xorl    %edi, %edi               # Byte offset within the row

.Lscale_vector:
    cmpq    %r10, %rdi
    jae     .Lscale_scalar
    vmovupd (%r15,%rdi), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%rdi)
    addq    $32, %rdi
    jmp     .Lscale_vector

.Lscale_scalar:
    cmpq    %r13, %rdi
    jae     .Lscale_done
    vmovsd  (%r15,%rdi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%rdi)
    addq    $8, %rdi
    jmp     .Lscale_scalar

.Lscale_done:
    # Accumulate alpha * A[i,k] * B[k,j] into C[i,j].
    movq    %rbx, %rax               # Pointer to A[i,k]
    movq    %rbp, %r8                # Pointer to B row k
    movq    %r14, %rdx               # k iterations remaining

.Lk_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2      # t = alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2

    xorl    %edi, %edi               # Byte offset within B/C rows

.Lj_vector:
    cmpq    %r10, %rdi
    jae     .Lj_scalar
    vmovupd (%r8,%rdi), %ymm3
    vmovupd (%r15,%rdi), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rdi)
    addq    $32, %rdi
    jmp     .Lj_vector

.Lj_scalar:
    cmpq    %r13, %rdi
    jae     .Lj_done
    vmovsd  (%r8,%rdi), %xmm3
    vmovsd  (%r15,%rdi), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rdi)
    addq    $8, %rdi
    jmp     .Lj_scalar

.Lj_done:
    addq    $8, %rax                 # Next A element in this row
    addq    %r13, %r8                # Next B row
    decq    %rdx
    jnz     .Lk_loop

    addq    %r11, %rbx               # Next A row
    addq    %r13, %r15               # Next C row
    decq    %r12
    jnz     .Lrow_loop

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
