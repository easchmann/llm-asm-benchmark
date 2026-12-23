    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)

syrk:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers
    subq    $64, %rsp
    movq    %rbx, -8(%rbp)
    movq    %r12, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r14, -32(%rbp)
    movq    %r15, -40(%rbp)

    # Arguments setup
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = m
    movq    %r8,  %r14        # r14 = C
    movq    %r9,  %r15        # r15 = A

    # alpha and beta in ymm0, ymm1
    vmovsd  %xmm0, %xmm2, %xmm2   # pad alpha
    vinsertf128 $1, %xmm2, %ymm2, %ymm0
    vmovsd  %xmm1, %xmm2, %xmm2   # pad beta
    vinsertf128 $1, %xmm2, %ymm2, %ymm1

    # Outer loop i
    xorq    %rcx, %rcx        # i = 0
outer:
    cmpq    %r12, %rcx
    jge     done

    # Row i of C, compute row offset = i * n
    movq    %rcx, %rax
    imul    %r12, %rax        # rax = i * n
    leaq    (%r14,%rax,8), %rsi  # rsi = &C[i][0]

    # Row i of A
    movq    %rcx, %rax
    imul    %r13, %rax        # rax = i * m
    leaq    (%r15,%rax,8), %rdi  # rdi = &A[i][0]

    # ----- part 1: scale lower triangle of C row i by beta -----
    # Use 4-doubles (ymm) chunks
    leaq    (%rsi,%rcx,8), %r8   # r8 = &C[i][i] + 8 (end pointer for j in [0..i])
    movq    %rsi, %r9
scale_loop:
    cmpq    %r8, %r9
    jae     scale_done
    leaq    32(%r9), %rax
    cmpq    %r8, %rax
    ja      scale_tail
    vmulpd  %ymm1, (%r9), %ymm2
    vmovupd %ymm2, (%r9)
    addq    $32, %r9
    jmp     scale_loop

scale_tail:
    # remaining 1..3 elements
scale_tail_loop:
    cmpq    %r8, %r9
    jae     scale_done
    vmulsd  (%r9), %xmm1, %xmm2
    vmovsd  %xmm2, (%r9)
    addq    $8, %r9
    jmp     scale_tail_loop

scale_done:

    # ----- part 2: accumulate alpha * A[i][k] * A[j][k] -----
    # For each k, compute a broadcast of alpha * A[i][k]
    xorq    %r10, %r10        # k = 0
k_loop:
    cmpq    %r13, %r10
    jge     k_done

    vmovsd  (%rdi,%r10,8), %xmm2   # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm3    # alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3      # broadcast to 4 elements

    # Row j of A at &A[j][0] = A + j*m + k
    # We need column k of A for j in [0..i]
    # Compute base pointer = A + k
    leaq    (%r15,%r10,8), %r11    # r11 = &A[0][k]
    # Now accumulate into C row
    movq    %rsi, %r9             # &C[i][0]
    xorq    %rdx, %rdx            # j = 0
    leaq    (%r9,%rcx,8), %r8     # r8 = &C[i][i]+8 (end)

acc_loop:
    cmpq    %r8, %r9
    jae     acc_done
    leaq    32(%r9), %rax
    cmpq    %r8, %rax
    ja      acc_tail

    # Load 4 elements of A[j][k], j=0..3
    vmovupd (%r11,%rdx,8), %ymm2   # assumes rdx=0? actually offset j
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, (%r9), %ymm4
    vmovupd %ymm4, (%r9)

    addq    $32, %r9
    addq    $4, %rdx
    jmp     acc_loop

acc_tail:
    cmpq    %r8, %r9
    jae     acc_done
    vmovsd  (%r11,%rdx,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%r9), %xmm2, %xmm4
    vmovsd  %xmm4, (%r9)
    addq    $8, %r9
    addq    $1, %rdx
    jmp     acc_tail

acc_done:

    addq    $1, %r10
    jmp     k_loop

k_done:

    addq    $1, %rcx
    jmp     outer

done:
    # restore regs
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15
    leave
    ret
    .size syrk, .-syrk
