.globl syrk
.type syrk, @function
.section .text

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # m
    movq %rdx, %r13          # C
    movq %rcx, %r14          # A

    # Store alpha and beta in callee-saved XMM? No, but we use xmm8-xmm15 which are caller-saved.
    # We'll just keep them in xmm12/xmm13 as they are volatile but we don't call anything.
    vmovapd %xmm0, %xmm12    # alpha
    vmovapd %xmm1, %xmm13    # beta

    # ------------------------------------------------------------------
    # Phase 1: Scale lower triangle of C by beta
    #   for i in 0..n-1:
    #       for j in 0..i: C[i*n + j] *= beta
    # ------------------------------------------------------------------
    xorq %r15, %r15          # i = 0
.Lscale_outer:
    cmpq %rbx, %r15
    jge .Lscale_done

    # r8 = &C[i*n]
    movq %r15, %rax
    imulq %rbx, %rax
    leaq (%r13,%rax,8), %r8

    xorq %r9, %r9            # j = 0
.Lscale_inner:
    cmpq %r15, %r9
    jg .Lscale_next_row

    # C[i*n + j] *= beta
    movsd (%r8,%r9,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    movsd %xmm0, (%r8,%r9,8)

    incq %r9
    jmp .Lscale_inner

.Lscale_next_row:
    incq %r15
    jmp .Lscale_outer
.Lscale_done:

    # ------------------------------------------------------------------
    # Phase 2: Rank-k update
    #   for i in 0..n-1:
    #       for k in 0..m-1:
    #           a_ik = A[i*m + k]
    #           tmp = alpha * a_ik
    #           for j in 0..i:
    #               C[i*n + j] += tmp * A[j*m + k]
    # ------------------------------------------------------------------
    xorq %r15, %r15          # i = 0
.Lupd_outer_i:
    cmpq %rbx, %r15
    jge .Lupd_done

    # r8 = &C[i*n]
    movq %r15, %rax
    imulq %rbx, %rax
    leaq (%r13,%rax,8), %r8

    # r9 = &A[i*m]
    movq %r15, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9

    # loop over k
    xorq %r10, %r10          # k = 0
.Lupd_k:
    cmpq %r12, %r10
    jge .Lupd_next_i

    # load a_ik = A[i*m + k]
    movsd (%r9,%r10,8), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0   # xmm0 = tmp = alpha * a_ik

    # loop over j from 0..i
    xorq %r11, %r11          # j = 0
.Lupd_j:
    cmpq %r15, %r11
    jg .Lupd_next_k

    # compute A[j*m + k] address: r14 + (j*m + k)*8
    movq %r11, %rax
    imulq %r12, %rax
    addq %r10, %rax          # rax = j*m + k
    movsd (%r14,%rax,8), %xmm1   # xmm1 = A[j*m + k]

    # C[i*n + j] += tmp * A[j*m + k]
    vmulsd %xmm0, %xmm1, %xmm1   # xmm1 = tmp * A[j*m + k]
    movsd (%r8,%r11,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%r8,%r11,8)

    incq %r11
    jmp .Lupd_j

.Lupd_next_k:
    incq %r10
    jmp .Lupd_k

.Lupd_next_i:
    incq %r15
    jmp .Lupd_outer_i
.Lupd_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size syrk, .-syrk
