# syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k] for j<=i
# C is n x n row-major, A is n x m row-major
# System V calling convention:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

.text
.globl syrk
.type syrk, @function

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters
    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = m
    movq    %rdx, %r13          # r13 = C
    movq    %rcx, %r14          # r14 = A

    # Save alpha and beta on stack (16 bytes aligned)
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)       # alpha at rsp
    movsd   %xmm1, 8(%rsp)      # beta at rsp+8

    # Main computation
    movq    $0, %r15            # i = 0

.Lmain_outer:
    cmpq    %rbx, %r15
    jge     .Lmain_done

    # i = r15
    # Compute Ai = A + i * m * 8
    movq    %r14, %rax
    movq    %r15, %r8
    imulq   %r12, %r8
    shlq    $3, %r8
    addq    %r8, %rax           # rax = Ai

    # Compute Ci = C + i * n * 8
    movq    %r13, %rcx
    movq    %r15, %r9
    imulq   %rbx, %r9
    shlq    $3, %r9
    addq    %r9, %rcx           # rcx = Ci

    # Load alpha and beta
    movsd   (%rsp), %xmm0       # alpha
    movsd   8(%rsp), %xmm1      # beta

    # j = 0
    movq    $0, %r10            # r10 = j

.Lmain_inner:
    cmpq    %r15, %r10
    jg      .Lmain_next_i

    # j = r10
    # Compute Aj = A + j * m * 8
    movq    %r14, %r9
    movq    %r10, %r8
    imulq   %r12, %r8
    shlq    $3, %r8
    addq    %r8, %r9            # r9 = Aj

    # Compute dot product: sum_{k=0}^{m-1} Ai[k] * Aj[k]
    # Ai = rax, Aj = r9
    xorpd   %xmm2, %xmm2        # xmm2 = 0.0
    xorq    %r8, %r8            # k = 0

.Ldot:
    cmpq    %r12, %r8
    jge     .Ldot_done

    movsd   (%rax,%r8,8), %xmm3
    movsd   (%r9,%r8,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r8
    jmp     .Ldot

.Ldot_done:
    # xmm2 = dot product
    # C[i][j] is at Ci + j * 8
    # j is in r10, Ci is in rcx
    movq    %r10, %r8
    imulq   $8, %r8
    addq    %rcx, %r8           # r8 = &C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * dot
    movsd   (%r8), %xmm3
    mulsd   %xmm1, %xmm3        # xmm3 = beta * C[i][j]
    mulsd   %xmm0, %xmm2        # xmm2 = alpha * dot
    addsd   %xmm3, %xmm2        # xmm2 = beta*C[i][j] + alpha*dot
    movsd   %xmm2, (%r8)

    incq    %r10
    jmp     .Lmain_inner

.Lmain_next_i:
    incq    %r15
    jmp     .Lmain_outer

.Lmain_done:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
