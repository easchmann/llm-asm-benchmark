#include <x86intrin.h>

.section .text
.balign 32
.globl heat3d
.type heat3d, @function
heat3d:
    .cfi_startproc
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    .cfi_def_cfa_offset 16
    .cfi_offset %rbp, -16
    pushq   %rbx
    .cfi_def_cfa_offset 24
    .cfi_offset %rbx, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %rbx        # n
    movq    %rdx, %r12        # A base
    movq    %rcx, %r13        # B base

    # Precompute constants
    movl    $0x3fc00000, %eax     # 1.5f
    vmovd   %eax, %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = 1.5
    movl    $0xbfc00000, %eax     # -0.125f
    vmovd   %eax, %xmm1
    vbroadcastsd %xmm1, %ymm1     # ymm1 = -0.125
    movl    $0x3fb00000, %eax     # 0.125f
    vmovd   %eax, %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = 0.125

    # Precompute strides
    movq    %rbx, %r8
    imulq   %rbx, %r8             # n*n
    movq    %r8, %r14             # stride_i = n*n
    movq    %rbx, %r9             # stride_j = n
    movq    $1, %r10              # stride_k = 1
    movq    %r8, %r11
    salq    $3, %r11              # stride_i_bytes = n*n*8
    movq    %r9, %r8
    salq    $3, %r8               # stride_j_bytes = n*8
    movq    %r10, %r9
    salq    $3, %r9               # stride_k_bytes = 8

    # Outer time step loop
    testq   %r15, %r15
    jle     .Lend

.Ltstep_loop:
    decq    %r15
    # swap A and B pointers
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %rsi, %r12
    movq    %rdi, %r13
    # r12 = src (old), r13 = dst (new)

    # i loop: 1 to n-2
    movq    $1, %rdi
.Li_loop:
    cmpq    %rbx, %rdi
    jge     .Li_end
    decq    %rbx
    cmpq    %rdi, %rbx
    jle     .Li_end
    incq    %rbx

    # j loop: 1 to n-2
    movq    $1, %rsi
.Lj_loop:
    cmpq    %rbx, %rsi
    jge     .Lj_end
    decq    %rbx
    cmpq    %rsi, %rbx
    jle     .Lj_end
    incq    %rbx

    # k loop vectorized: k = 1 to n-2, step 4
    # Compute base pointers for this (i,j)
    # src_base = r12 + i*stride_i + j*stride_j + k*stride_k
    # We'll compute base offset for k=1
    movq    %rdi, %rax
    imulq   %r14, %rax            # i * n*n
    movq    %rsi, %rdx
    imulq   %rbx, %rdx            # j * n
    addq    %rdx, %rax
    addq    $1, %rax              # k=1
    salq    $3, %rax              # *8
    leaq    (%r12,%rax), %rbp     # src base for k=1
    leaq    (%r13,%rax), %r11     # dst base for k=1

    # Precompute neighbor base pointers
    # src_i_plus = src_base + stride_i_bytes
    # src_i_minus = src_base - stride_i_bytes
    # src_j_plus = src_base + stride_j_bytes
    # src_j_minus = src_base - stride_j_bytes
    leaq    (%rbp,%r11), %r8      # src_i_plus
    leaq    (%rbp,%r11), %r9      # will adjust
    subq    %r11, %r9
    subq    %r11, %r9             # src_i_minus
    leaq    (%rbp,%r8), %r10      # src_j_plus
    leaq    (%rbp,%r8), %rax
    subq    %r8, %rax
    subq    %r8, %rax             # src_j_minus

    # k loop
    movq    %rbx, %rcx
    subq    $1, %rcx              # n-1
    subq    $1, %rcx              # n-2
    subq    $1, %rcx              # we start at k=1, so iterations = n-2
    # Process 4 elements per iteration
    shrq    $2, %rcx
    jz      .Lk_scalar

.Lk_vector:
    # Load center
    vmovupd (%rbp), %ymm3
    # Load i neighbors
    vmovupd (%r8), %ymm4
    vmovupd (%r9), %ymm5
    # Load j neighbors
    vmovupd (%r10), %ymm6
    vmovupd (%rax), %ymm7
    # Load k neighbors (k+1 and k-1)
    vmovupd 32(%rbp), %ymm8      # k+1
    vmovupd -32(%rbp), %ymm9     # k-1

    # Compute Laplacian
    # D_i = i_plus + i_minus - 2*center
    vaddpd  %ymm5, %ymm4, %ymm4   # i_plus + i_minus
    vaddpd  %ymm3, %ymm3, %ymm5   # 2*center
    vsubpd  %ymm5, %ymm4, %ymm4   # D_i

    # D_j = j_plus + j_minus - 2*center
    vaddpd  %ymm7, %ymm6, %ymm6   # j_plus + j_minus
    vsubpd  %ymm5, %ymm6, %ymm6   # D_j

    # D_k = k_plus + k_minus - 2*center
    vaddpd  %ymm9, %ymm8, %ymm8   # k_plus + k_minus
    vsubpd  %ymm5, %ymm8, %ymm8   # D_k

    # Sum = D_i + D_j + D_k
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm8, %ymm4, %ymm4

    # Update: dst = center + 0.125 * Sum
    vmulpd  %ymm2, %ymm4, %ymm4   # 0.125 * Sum
    vaddpd  %ymm3, %ymm4, %ymm4   # center + ...
    vmovupd %ymm4, (%r11)         # store

    # Advance pointers by 4*8 = 32 bytes
    addq    $32, %rbp
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %rax
    addq    $32, %r11

    decq    %rcx
    jnz     .Lk_vector

    # Scalar remainder for k
    movq    %rbx, %rcx
    subq    $1, %rcx
    subq    $1, %rcx
    andq    $3, %rcx
    jz      .Lk_done

.Lk_scalar:
    # Process remaining 1-3 elements with scalar
    movq    %rbp, %r8
    movq    %r11, %r9
    movq    %r12, %r10
    movq    %r13, %r11
.Lk_scalar_loop:
    # Load center and neighbors
    vmovsd  (%r8), %xmm0
    vmovsd  (%r8,%r14,8), %xmm1      # i+1
    vmovsd  (%r8,%r14,-8), %xmm2     # i-1
    vmovsd  (%r8,%rbx,8), %xmm3      # j+1
    vmovsd  (%r8,%rbx,-8), %xmm4     # j-1
    vmovsd  8(%r8), %xmm5            # k+1
    vmovsd  -8(%r8), %xmm6           # k-1

    # Laplacian
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm7
    vsubsd  %xmm7, %xmm1, %xmm1      # D_i

    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm7, %xmm3, %xmm3      # D_j

    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm7, %xmm5, %xmm5      # D_k

    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1      # Sum

    vmulsd  %xmm2, %xmm1, %xmm1      # 0.125 * Sum (xmm2=0.125)
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lk_scalar_loop

.Lk_done:
    incq    %rsi
    jmp     .Lj_loop

.Lj_end:
    incq    %rdi
    jmp     .Li_loop

.Li_end:
    testq   %r15, %r15
    jg      .Ltstep_loop

.Lend:
    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbx
    .cfi_def_cfa_offset 16
    popq    %rbp
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size heat3d, .-heat3d
