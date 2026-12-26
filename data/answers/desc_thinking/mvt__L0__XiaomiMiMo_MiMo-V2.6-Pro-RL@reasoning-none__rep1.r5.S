.section .text
.globl mvt
.type mvt, @function

mvt:
    # Args (System V AMD64): rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
    # We need to keep n, x1, x2, A across both parts, so push callee-saved regs.
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r12          # r12 = y_1
    movq    %r8,  %rbp          # rbp = y_2
    movq    %r9,  %rbx          # rbx = A

    testq   %r15, %r15
    je      .Ldone

    # ------------------------------------------------------------------
    # Part 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    # ------------------------------------------------------------------
    xorq    %rax, %rax          # i = 0
.Lp1_row:
    cmpq    %r15, %rax
    jge     .Lp1_row_done

    # rdx = &A[i*n]
    movq    %rax, %rdx
    imulq   %r15, %rdx
    leaq    (%rbx, %rdx, 8), %rdx

    # load x1[i] into xmm0
    movsd   (%r14, %rax, 8), %xmm0

    xorq    %rcx, %rcx          # j = 0

    # vector loop
.Lp1_vec:
    movq    %r15, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jl      .Lp1_scalar

    vmovupd (%rdx, %rcx, 8), %ymm1
    vmovupd (%r12, %rcx, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $4, %rcx
    jmp     .Lp1_vec

.Lp1_scalar:
    cmpq    %r15, %rcx
    jge     .Lp1_row_merge

    movsd   (%rdx, %rcx, 8), %xmm1
    mulsd   (%r12, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lp1_scalar

.Lp1_row_merge:
    movsd   %xmm0, (%r14, %rax, 8)
    incq    %rax
    jmp     .Lp1_row

.Lp1_row_done:
    # ------------------------------------------------------------------
    # Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # ------------------------------------------------------------------
    xorq    %rax, %rax          # i = 0
.Lp2_row:
    cmpq    %r15, %rax
    jge     .Ldone

    movsd   (%r13, %rax, 8), %xmm0   # x2[i]

    xorq    %rcx, %rcx               # j = 0
    vxorpd  %ymm5, %ymm5, %ymm5      # acc0 (partial sums vector)
    vxorpd  %ymm6, %ymm6, %ymm6

    movq    %r15, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jl      .Lp2_scalar

.Lp2_vec:
    # Compute addresses for A[j*n + i] for j=rcx..rcx+3 (stride n between rows)
    # We do scalar gathers manually; use scalar multiply-accumulate
    # but we'll just do scalar for simplicity of stride. Actually let's do 4-wide scalar-ish but keep it simple:
    # Load A[rcx*n + i], A[(rcx+1)*n + i], ... using imul each.
    # To keep efficiency moderate, go scalar.

    # Fall through to scalar

.Lp2_scalar:
    cmpq    %r15, %rcx
    jge     .Lp2_scalar_done

    movq    %rcx, %rdx
    imulq   %r15, %rdx
    addq    %rax, %rdx
    movsd   (%rbx, %rdx, 8), %xmm1
    mulsd   (%rbp, %rcx, 8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lp2_scalar

.Lp2_scalar_done:
    movsd   %xmm0, (%r13, %rax, 8)
    incq    %rax
    jmp     .Lp2_row

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
