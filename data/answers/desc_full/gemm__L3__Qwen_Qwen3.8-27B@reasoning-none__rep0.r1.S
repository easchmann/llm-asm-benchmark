.text
.globl gemm
.type gemm, @function

# System V AMD64 calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# xmm0 = alpha
# xmm1 = beta
# rcx = C
# r8  = A
# r9  = B

# Callee-saved: rbp, rbx, r12-r15

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $32, %rsp

    # Save alpha and beta
    movsd   %xmm0, 24(%rsp)    # alpha
    movsd   %xmm1, 16(%rsp)    # beta

    # Save integer parameters
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk
    movq    %rcx, %rbx         # rbx = C
    movq    %r8,  %rbp         # rbp = A
    movq    %r9,  %r15         # r15 = B

    # i = 0
    xorl    %r11d, %r11d       # r11 = i

.Louter_loop:
    cmpl    %r12d, %r11d       # i < ni?
    jge     .Ldone

    # j = 0
    xorl    %r10d, %r10d

.Lmiddle_loop:
    cmpl    %r13d, %r10d       # j < nj?
    jge     .Lnext_i

    # accumulator = 0.0
    xorps   %xmm0, %xmm0

    # Precompute A row pointer: &A[i][0] = A + i * nk * 8
    movq    %r11, %rax
    imulq   %r14, %rax         # rax = i * nk
    leaq    (%rax, %rax, 7), %rax   # rax = i * nk * 8
    addq    %rbp, %rax         # rax = &A[i][0]

    # k loop
    xorl    %edx, %edx         # rdx = k (use rdx as k counter)

.Linner_loop:
    cmpl    %r14d, %edx        # k < nk?
    jge     .Lupdate_c

    # A[i][k] = A[i][0] + k * 8
    leaq    (%rax, %rdx, 8), %rcx    # rcx = &A[i][k]
    movsd   (%rcx), %xmm1             # xmm1 = A[i][k]

    # B[k][j] = B + (k * nj + j) * 8
    movq    %rdx, %rdi
    imulq   %r13, %rdi        # rdi = k * nj
    addq    %r10, %rdi        # rdi = k * nj + j
    leaq    (%rdi, %rdi, 7), %rdi   # rdi = (k*nj+j) * 8
    addq    %r15, %rdi        # rdi = &B[k][j]
    movsd   (%rdi), %xmm2             # xmm2 = B[k][j]

    # xmm0 += xmm1 * xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # k++
    incl    %edx
    jmp     .Linner_loop

.Lupdate_c:
    # C[i][j] = alpha * sum + beta * C[i][j]
    # C[i][j] = C + (i * nj + j) * 8
    movq    %r11, %rax
    imulq   %r13, %rax        # rax = i * nj
    addq    %r10, %rax        # rax = i * nj + j
    leaq    (%rax, %rax, 7), %rax   # rax = (i*nj+j) * 8
    addq    %rbx, %rax        # rax = &C[i][j]

    # Load C[i][j]
    movsd   (%rax), %xmm2             # xmm2 = C[i][j]

    # Load alpha and beta
    movsd   24(%rsp), %xmm3           # xmm3 = alpha
    movsd   16(%rsp), %xmm4           # xmm4 = beta

    # xmm1 = alpha * sum
    mulsd   %xmm0, %xmm3              # xmm3 = alpha * sum

    # xmm2 = beta * C[i][j]
    mulsd   %xmm2, %xmm4              # xmm4 = beta * C[i][j]

    # xmm3 = alpha*sum + beta*C
    addsd   %xmm4, %xmm3

    # Store back
    movsd   %xmm3, (%rax)

    # j++
    incl    %r10d
    jmp     .Lmiddle_loop

.Lnext_i:
    # i++
    incl    %r11d
    jmp     .Louter_loop

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
