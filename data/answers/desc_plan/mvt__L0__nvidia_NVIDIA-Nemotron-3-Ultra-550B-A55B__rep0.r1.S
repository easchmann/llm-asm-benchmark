.section .text
.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12

    # rbx = n (preserved across loops)
    # r12 = row stride in bytes = n * 8
    movq %rdi, %rbx
    movq %rdi, %r12
    shlq $3, %r12

    # Argument register map (System V AMD64):
    # rdi = n (now in rbx), rsi = x1, rdx = x2,
    # rcx = y_1, r8 = y_2, r9 = A

    # ============================================================
    # Loop 1: x1 += A * y_1   (row-major access, vectorized inner loop)
    # ============================================================
    xorq %rdi, %rdi              # i = 0
.L_outer1:
    cmpq %rbx, %rdi
    jge .L_outer1_end            # if i >= n, done

    # r10 = &A[i][0] = A + i * stride
    movq %rdi, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movq %rax, %r10

    vxorpd %ymm2, %ymm2, %ymm2   # clear 4-lane accumulator
    xorq %r11, %r11              # j = 0

    # Vector loop runs while j <= n-4  (i.e., j < n-3)
    movq %rbx, %rax
    subq $3, %rax                # rax = n - 3
.L_inner1_vec:
    cmpq %rax, %r11
    jge .L_inner1_vec_end

    vmovupd (%rcx, %r11, 8), %ymm0       # load y_1[j..j+3]
    vmovupd (%r10, %r11, 8), %ymm1       # load A[i][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm0           # multiply
    vaddpd %ymm0, %ymm2, %ymm2           # accumulate

    addq $4, %r11
    jmp .L_inner1_vec
.L_inner1_vec_end:

    # Horizontal sum of ymm2 -> low 64 bits of xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Scalar remainder for j
.L_inner1_scalar:
    cmpq %rbx, %r11
    jge .L_inner1_scalar_end

    movsd (%rcx, %r11, 8), %xmm0         # y_1[j]
    mulsd (%r10, %r11, 8), %xmm0         # * A[i][j]
    addsd %xmm0, %xmm2

    addq $1, %r11
    jmp .L_inner1_scalar
.L_inner1_scalar_end:

    # x1[i] += sum  (addsd does not support memory destination)
    addsd (%rsi, %rdi, 8), %xmm2         # xmm2 = sum + x1[i]
    movsd %xmm2, (%rsi, %rdi, 8)         # x1[i] = xmm2

    addq $1, %rdi
    jmp .L_outer1
.L_outer1_end:

    # ============================================================
    # Loop 2: x2 += A^T * y_2   (column access, vectorized outer loop)
    # ============================================================
    xorq %rdi, %rdi              # i = 0

    # Vector outer loop runs while i <= n-4  (i < n-3)
    movq %rbx, %rax
    subq $3, %rax                # rax = n - 3
.L_outer2_vec:
    cmpq %rax, %rdi
    jge .L_outer2_vec_end

    vmovupd (%rdx, %rdi, 8), %ymm3       # load x2[i..i+3]
    vxorpd %ymm2, %ymm2, %ymm2           # clear 4-lane accumulator
    movq %r9, %r10                       # row_ptr = A
    xorq %r11, %r11                      # j = 0

.L_inner2_vec:
    cmpq %rbx, %r11
    jge .L_inner2_vec_end

    vbroadcastsd (%r8, %r11, 8), %ymm0   # broadcast y_2[j]
    vmovupd (%r10, %rdi, 8), %ymm1       # load A[j][i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2

    addq %r12, %r10              # row_ptr += stride
    addq $1, %r11
    jmp .L_inner2_vec
.L_inner2_vec_end:

    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx, %rdi, 8)       # store x2[i..i+3]

    addq $4, %rdi
    jmp .L_outer2_vec
.L_outer2_vec_end:

    # Scalar remainder for i (last 1-3 elements)
.L_outer2_scalar:
    cmpq %rbx, %rdi
    jge .L_outer2_scalar_end

    vxorpd %xmm2, %xmm2, %xmm2           # scalar accumulator
    movq %r9, %r10                       # row_ptr = A
    xorq %r11, %r11                      # j = 0

.L_inner2_scalar:
    cmpq %rbx, %r11
    jge .L_inner2_scalar_end

    movsd (%r8, %r11, 8), %xmm0          # y_2[j]
    mulsd (%r10, %rdi, 8), %xmm0         # * A[j][i]
    addsd %xmm0, %xmm2

    addq %r12, %r10
    addq $1, %r11
    jmp .L_inner2_scalar
.L_inner2_scalar_end:

    # x2[i] += sum  (addsd does not support memory destination)
    addsd (%rdx, %rdi, 8), %xmm2         # xmm2 = sum + x2[i]
    movsd %xmm2, (%rdx, %rdi, 8)         # x2[i] = xmm2

    addq $1, %rdi
    jmp .L_outer2_scalar
.L_outer2_scalar_end:

    # Epilogue
    vzeroupper
    popq %r12
    popq %rbx
    ret

.size mvt, .-mvt
