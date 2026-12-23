# dot product of two double arrays
# double dot(long n, const double *x, const double *y)
# System V AMD64 ABI: n in %rdi, x in %rsi, y in %rdx, return in %xmm0

.text
.p2align 4
.globl dot
.type dot, @function

dot:
    # Prologue: save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11        # r11 = n (loop counter)
    movq    %rsi, %r12        # r12 = x (base pointer)
    movq    %rdx, %r13        # r13 = y (base pointer)

    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = running sum (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = second accumulator for ILP
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = third accumulator
    vxorpd  %ymm3, %ymm3, %ymm3   # ymm3 = fourth accumulator

    testq   %r11, %r11
    jle     .L_horizontal_add   # n <= 0 (should not happen per spec)

    # Align pointers to 32-byte boundary for aligned loads
    movq    %r12, %rax
    andq    $31, %rax
    jz      .L_x_aligned

    # x not aligned: process leading elements until x is aligned
    movq    %r11, %rcx
    negq    %rax
    shrq    $3, %rax            # bytes to next 32-byte boundary / 8
    cmpq    %rax, %rcx
    cmovg   %rcx, %rax          # rax = min(misalign_elements, n)
    testq   %rax, %rax
    jz      .L_x_aligned

.L_scalar_align_loop:
    vmovsd  (%r12), %xmm4
    vmulsd  (%r13), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0     # accumulate in low lane of ymm0
    addq    $8, %r12
    addq    $8, %r13
    decq    %rax
    jnz     .L_scalar_align_loop

    subq    %rax, %r11
    testq   %r11, %r11
    jle     .L_horizontal_add

.L_x_aligned:
    # Check y alignment
    movq    %r13, %rax
    andq    $31, %rax
    jz      .L_both_aligned

    # y not aligned: use unaligned vector loads for y
    cmpq    $4, %r11
    jl      .L_tail

.L_vec_unaligned_y:
    vmovapd (%r12), %ymm4          # aligned load x
    vmovupd (%r13), %ymm5          # unaligned load y
    vfmadd231pd %ymm4, %ymm5, %ymm0    # ymm0 += x * y
    vmovapd 32(%r12), %ymm4
    vmovupd 32(%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vmovapd 64(%r12), %ymm4
    vmovupd 64(%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovapd 96(%r12), %ymm4
    vmovupd 96(%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    $128, %r12
    addq    $128, %r13
    subq    $16, %r11
    cmpq    $16, %r11
    jge     .L_vec_unaligned_y

    # Process remaining 4-element chunks
    cmpq    $4, %r11
    jl      .L_tail

.L_vec_unaligned_y_4:
    vmovapd (%r12), %ymm4
    vmovupd (%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .L_vec_unaligned_y_4

    jmp     .L_tail

.L_both_aligned:
    # Both pointers aligned: use 4-way unrolled loop with aligned loads
    cmpq    $16, %r11
    jl      .L_vec_aligned_4

.L_vec_aligned_16:
    vmovapd (%r12), %ymm4
    vmovapd (%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0

    vmovapd 32(%r12), %ymm4
    vmovapd 32(%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm1

    vmovapd 64(%r12), %ymm4
    vmovapd 64(%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2

    vmovapd 96(%r12), %ymm4
    vmovapd 96(%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    addq    $128, %r12
    addq    $128, %r13
    subq    $16, %r11
    cmpq    $16, %r11
    jge     .L_vec_aligned_16

.L_vec_aligned_4:
    cmpq    $4, %r11
    jl      .L_tail

.L_vec_aligned_4_loop:
    vmovapd (%r12), %ymm4
    vmovapd (%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm0
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r11
    cmpq    $4, %r11
    jge     .L_vec_aligned_4_loop

.L_tail:
    # Process remaining 0-3 elements with scalar code
    testq   %r11, %r11
    jz      .L_horizontal_add

.L_scalar_tail:
    vmovsd  (%r12), %xmm4
    vmulsd  (%r13), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %r12
    addq    $8, %r13
    decq    %r11
    jnz     .L_scalar_tail

.L_horizontal_add:
    # Combine the four vector accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add within 128-bit
    # result now in low 64 bits of xmm0

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size dot, .-dot
