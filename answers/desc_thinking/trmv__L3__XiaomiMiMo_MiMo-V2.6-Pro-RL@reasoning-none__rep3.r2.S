    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#
# Parameters (System V):
#   rdi = n
#   rsi = L (row-major, leading dimension = n)
#   rdx = x
#   rcx = y

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = L
    movq    %rdx, %r10         # r10 = x
    movq    %rcx, %r11         # r11 = y

    leaq    0(,%r8,8), %r12    # r12 = n * 8 (row stride in bytes)

    movq    $0, %rbx           # rbx = i (row index)

.L_row_loop:
    cmpq    %r8, %rbx
    jge     .L_done

    # Compute base of row i in L: L + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r9, %rax          # rax = &L[i][0]

    # Inner loop processes j = 0 .. i (inclusive), i.e. i+1 terms
    leaq    1(%rbx), %r13      # r13 = i + 1  (number of terms)

    # Accumulator in ymm0
    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %r14, %r14         # j = 0

    # --- Vectorized part: 8 doubles (full ymm) at a time ---
.L_vec8:
    leaq    8(%r14), %r15
    cmpq    %r13, %r15
    jg      .L_vec4

    vmovupd (%rax, %r14, 8), %ymm3
    vmovupd (%r10, %r14, 8), %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm0

    addq    $8, %r14
    jmp     .L_vec8

    # --- Vectorized part: 4 doubles (lower half of ymm) ---
.L_vec4:
    leaq    4(%r14), %r15
    cmpq    %r13, %r15
    jg      .L_scalar

    vmovupd (%rax, %r14, 8), %xmm3
    vmovupd (%r10, %r14, 8), %xmm4
    vfmadd231pd %xmm4, %xmm3, %xmm0

    addq    $4, %r14
    jmp     .L_vec4

    # --- Scalar remainder: 1 double at a time ---
.L_scalar:
    cmpq    %r13, %r14
    jge     .L_reduce

    vmovsd  (%rax, %r14, 8), %xmm3
    vmovsd  (%r10, %r14, 8), %xmm4
    vfmadd231sd %xmm4, %xmm3, %xmm0

    incq    %r14
    jmp     .L_scalar

.L_reduce:
    # Sum 4 lanes of ymm0 into a single scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0

    vmovsd   %xmm0, (%r11, %rbx, 8)

    incq    %rbx
    jmp     .L_row_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
