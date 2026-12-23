# gemm: C = alpha * A * B + beta * C
#
# C is ni x nj, A is ni x nk, B is nk x nj, all row-major.
#
# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8  = A
#   %r9  = B

.text
.globl gemm
.type gemm, @function

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta on stack (they are in caller-saved xmm regs)
    # Also save B pointer on stack since r9 is caller-saved
    subq    $24, %rsp          # 16 bytes for alpha+beta, 8 bytes for B pointer

    movsd   %xmm0, 16(%rsp)    # save alpha
    movsd   %xmm1, 8(%rsp)     # save beta
    movq    %r9,   0(%rsp)     # save B pointer

    movq    %rdi, %rbx         # rbx  = ni
    movq    %rsi, %r12         # r12  = nj
    movq    %rdx, %r13         # r13  = nk
    movq    %rcx, %r14         # r14  = C
    movq    %r8,  %r15         # r15  = A

    # r11 = i, r10 = j, rcx = k (caller-saved, safe to use)

    xorq    %r11, %r11         # i = 0

.Louter_loop:
    cmpq    %rbx, %r11
    je      .Ldone_i

    xorq    %r10, %r10         # j = 0

.Lmiddle_loop:
    cmpq    %r12, %r10
    je      .Lnext_i

    xorq    %rcx, %rcx         # k = 0

    # dot = 0.0
    pxor    %xmm2, %xmm2

.Linner_loop:
    cmpq    %r13, %rcx
    je      .Linner_done

    # Load A[i][k]: A + (i*nk + k) * 8
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    movsd   (%r15, %rax, 8), %xmm3

    # Load B[k][j]: B + (k*nj + j) * 8
    movq    0(%rsp), %rax      # B pointer
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %r10, %rdx
    movsd   (%rax, %rdx, 8), %xmm4

    # dot += A[i][k] * B[k][j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
    jmp     .Linner_loop

.Linner_done:
    # C[i][j] = alpha * dot + beta * C[i][j]
    movq    %r11, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    movsd   (%r14, %rax, 8), %xmm5

    movsd   16(%rsp), %xmm6    # alpha
    mulsd   %xmm2, %xmm6       # alpha * dot

    movsd   8(%rsp), %xmm7     # beta
    mulsd   %xmm5, %xmm7       # beta * C[i][j]

    addsd   %xmm7, %xmm6       # alpha*dot + beta*C[i][j]
    movsd   %xmm6, (%r14, %rax, 8)

    incq    %r10
    jmp     .Lmiddle_loop

.Lnext_i:
    incq    %r11
    jmp     .Louter_loop

.Ldone_i:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
