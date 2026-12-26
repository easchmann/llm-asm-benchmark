#include <sys/asm.h>

.text
.global mvt
.type mvt, @function

mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %rbp        # x1
    movq    %rdx, %r12        # x2
    movq    %rcx, %r13        # y_1
    movq    %r8,  %r14        # y_2
    movq    %r9,  %r15        # A

    # Compute stride = n * 8
    movq    %rbx, %r10
    shlq    $3, %r10          # stride = n * 8

    # Compute n4_bytes = (n & ~3) * 8
    movq    %rbx, %rax
    andq    $~3, %rax         # round down to multiple of 4
    shlq    $3, %rax          # n4_bytes = (n & ~3) * 8

    # ------------------------------------------------------------
    # First loop: x1[i] += sum_j A[i][j] * y_1[j]
    # ------------------------------------------------------------

    # Set up end pointers for y_1 vector/scalar loops
    movq    %r13, %rdi        # y_1
    addq    %rax, %rdi        # y1_end_vec = y_1 + n4_bytes
    movq    %r13, %rsi
    addq    %r10, %rsi        # y1_end = y_1 + stride

    # row_ptr starts at A (row 0)
    movq    %r15, %r11

    # Outer loop over i
    xorq    %r9, %r9          # i = 0

x1_outer_loop:
    cmpq    %rbx, %r9
    jge     x1_outer_done

    # Initialize accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # y1_ptr = y_1
    movq    %r13, %r8

    # Vectorized inner loop (4 elements per iteration)
x1_vec_loop:
    cmpq    %rdi, %r8
    jge     x1_hsum

    vmovupd (%r8), %ymm1          # load 4 y_1
    vmovupd (%r11), %ymm2         # load 4 A[i][j]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2

    addq    $32, %r8              # y1_ptr += 4*8
    addq    $32, %r11             # row_ptr += 4*8
    jmp     x1_vec_loop

    # Horizontal sum of YMM0 -> XMM0
x1_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    # Scalar remainder loop
x1_scalar_loop:
    cmpq    %rsi, %r8
    jge     x1_update

    vmovsd  (%r8), %xmm1          # load y_1[j]
    vmulsd  (%r11), %xmm1, %xmm1  # xmm1 *= A[i][j]
    vaddsd  %xmm1, %xmm0, %xmm0   # accumulate

    addq    $8, %r8
    addq    $8, %r11
    jmp     x1_scalar_loop

    # Update x1[i]
x1_update:
    vmovsd  (%rbp,%r9,8), %xmm1   # load x1[i]
    vaddsd  %xmm0, %xmm1, %xmm0   # xmm0 = sum + x1[i]
    vmovsd  %xmm0, (%rbp,%r9,8)   # store x1[i]

    incq    %r9
    # r11 already points to next row (advanced by stride in inner loop)
    jmp     x1_outer_loop

x1_outer_done:

    # ------------------------------------------------------------
    # Second loop: x2[i] += sum_j A[j][i] * y_2[j]
    # ------------------------------------------------------------

    # Set up end pointers for x2 vector/scalar loops
    movq    %r12, %rdi        # x2
    addq    %rax, %rdi        # x2_end_vec = x2 + n4_bytes
    movq    %r12, %rsi
    addq    %r10, %rsi        # x2_end = x2 + stride

    # row_base starts at A (row 0)
    movq    %r15, %r11

    # Outer loop over j
    xorq    %r9, %r9          # j = 0

x2_outer_loop:
    cmpq    %rbx, %r9
    jge     x2_outer_done

    # Broadcast y_2[j] to YMM1, keep scalar copy in XMM4
    vbroadcastsd (%r14,%r9,8), %ymm1
    vmovsd       (%r14,%r9,8), %xmm4

    # x2_ptr = x2
    movq    %r12, %r8
    # row_ptr = row_base (in r11)

    # Vectorized inner loop (4 elements per iteration)
x2_vec_loop:
    cmpq    %rdi, %r8
    jge     x2_scalar_loop

    vmovupd (%r8), %ymm2           # load 4 x2
    vmovupd (%r11), %ymm3          # load 4 A[j][i]
    vfmadd231pd %ymm3, %ymm1, %ymm2  # ymm2 = ymm3 * ymm1 + ymm2
    vmovupd %ymm2, (%r8)           # store updated x2

    addq    $32, %r8
    addq    $32, %r11
    jmp     x2_vec_loop

    # Scalar remainder loop
x2_scalar_loop:
    cmpq    %rsi, %r8
    jge     x2_outer_next

    vmovsd  (%r8), %xmm2           # load x2[i]
    vmulsd  (%r11), %xmm4, %xmm3   # xmm3 = A[j][i] * y_2[j]
    vaddsd  %xmm3, %xmm2, %xmm2    # xmm2 += product
    vmovsd  %xmm2, (%r8)           # store x2[i]

    addq    $8, %r8
    addq    $8, %r11
    jmp     x2_scalar_loop

x2_outer_next:
    incq    %r9
    # r11 already points to next row (advanced by stride in inner loop)
    jmp     x2_outer_loop

x2_outer_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
