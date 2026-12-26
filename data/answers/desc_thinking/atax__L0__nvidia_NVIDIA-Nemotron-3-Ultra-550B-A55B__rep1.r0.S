.section .text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy parameters to callee-saved registers
    movq    %rdi, %rbx        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A_base
    movq    %rcx, %r14        # x_base
    movq    %r8,  %r15        # y_base
    movq    %r9,  %r10        # tmp_base

    # Zero y array (n elements)
    movq    %r15, %rdx        # temporary pointer to y
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax
    shrq    $2, %rax          # n/4
    testq   %rax, %rax
    jz      .Lzero_rem
.Lzero_vec:
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    decq    %rax
    jnz     .Lzero_vec
.Lzero_rem:
    movq    %r12, %rax
    andq    $3, %rax          # n%4
    testq   %rax, %rax
    jz      .Louter_init
.Lzero_scalar:
    movq    $0, (%rdx)
    addq    $8, %rdx
    decq    %rax
    jnz     .Lzero_scalar

.Louter_init:
    # Precompute constants
    movq    %r12, %rdi
    shlq    $3, %rdi          # row stride = n*8
    movq    %r12, %r8
    shrq    $2, %r8           # n_vec = n/4
    movq    %r12, %rdx
    andq    $3, %rdx          # n_rem = n%4

    # Initialize row pointer and tmp pointer
    movq    %r13, %r11        # current row of A
    movq    %r10, %r9         # current tmp element

    # Outer loop over i = 0..m-1
.Louter:
    testq   %rbx, %rbx
    jz      .Ldone

    # ---- Compute tmp[i] = dot(A_row, x) ----
    movq    %r11, %rsi        # temporary A pointer
    movq    %r14, %rcx        # temporary x pointer
    movq    %r8,  %rax        # copy of n_vec
    vxorpd  %ymm1, %ymm1, %ymm1   # vector accumulator
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar remainder accumulator

    testq   %rax, %rax
    jz      .Ldot_rem
.Ldot_vec:
    vmovupd (%rsi), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rcx
    decq    %rax
    jnz     .Ldot_vec

.Ldot_rem:
    movq    %rdx, %rax        # copy of n_rem
    testq   %rax, %rax
    jz      .Ldot_done
.Ldot_scalar:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    addq    $8, %rsi
    addq    $8, %rcx
    decq    %rax
    jnz     .Ldot_scalar

.Ldot_done:
    # Horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # Add scalar remainder
    vaddsd  %xmm5, %xmm1, %xmm1
    # Store tmp[i]
    vmovsd  %xmm1, (%r9)

    # ---- Update y: y += tmp[i] * A_row ----
    vbroadcastsd (%r9), %ymm2       # broadcast tmp[i]

    movq    %r11, %rsi        # temporary A pointer (start of row)
    movq    %r15, %rcx        # temporary y pointer
    movq    %r8,  %rax        # copy of n_vec

    testq   %rax, %rax
    jz      .Lupdate_rem
.Lupdate_vec:
    vmovupd (%rsi), %ymm3
    vmovupd (%rcx), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    addq    $32, %rsi
    addq    $32, %rcx
    decq    %rax
    jnz     .Lupdate_vec

.Lupdate_rem:
    movq    %rdx, %rax        # copy of n_rem
    testq   %rax, %rax
    jz      .Lupdate_done
.Lupdate_scalar:
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rcx), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3   # xmm2 holds tmp[i] in low 64 bits
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx)
    addq    $8, %rsi
    addq    $8, %rcx
    decq    %rax
    jnz     .Lupdate_scalar

.Lupdate_done:
    # Advance to next row
    addq    %rdi, %r11        # row pointer += stride
    addq    $8, %r9           # tmp pointer += 8
    decq    %rbx              # decrement m counter
    jnz     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
