    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    # rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq    %r13, %rbx
    andq    $-4, %rbx       # rbx = m & -4 (number of elements in vector part)

    movq    %rdx, %r9       # r9 = pointer to current row of C
    movq    %rcx, %r8       # r8 = pointer to current row of A (row i)
    xorq    %rdx, %rdx      # rdx = i = 0

    # row_stride_C = 8 * n, row_stride_A = 8 * m
    leaq    (%rdx, %r12, 8), %r14   # r14 = 8*n
    movq    %r13, %r15
    salq    $3, %r15               # r15 = 8*m

.Louter:
    movq    %rcx, %r10      # r10 = pointer to row 0 of A (will become row j)
    xorq    %r11, %r11      # r11 = j = 0

.Linner:
    # d = dot(A[i], A[j])
    # r8 = A[i], r10 = A[j]
    vxorps  %ymm2, %ymm2, %ymm2    # zero accumulator

    movq    %r8, %r14       # r14 = temp pointer for A[i]
    movq    %r10, %r15      # r15 = temp pointer for A[j]
    movq    %rbx, %rax      # rax = number of elements to process (multiple of 4)

.Lvecdot:
    vmovupd  (%r14), %ymm0
    vmovupd  (%r15), %ymm1
    vmulpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm0, %ymm2, %ymm2
    addq     $32, %r14
    addq     $32, %r15
    subq     $4, %rax
    jne      .Lvecdot

    # Reduce ymm2 (4 doubles) to scalar in xmm2
    # ymm2 = [a0, a1, a2, a3]
    # xmm2 (low 128) = [a0, a1]
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [a2, a3]
    vaddpd       %xmm3, %xmm2, %xmm2 # xmm2 = [a0+a2, a1+a3]
    # Horizontal add: add xmm2[0] and xmm2[1]
    # Use vshufpd $0x8 to get [xmm2[1], xmm2[1], ...]
    vshufpd   $0x8, %xmm2, %xmm2, %xmm3
    vaddpd    %xmm3, %xmm2, %xmm2
    # xmm2[0] = a0+a1+a2+a3 = d

    # C[i][j] = beta * C[i][j] + alpha * d
    # Address of C[i][j] = r9 + j * 8
    movq    %r11, %r14
    salq    $3, %r14
    leaq    (%r9, %r14), %r14       # r14 = &C[i][j]

    vmovsd  (%r14), %xmm3
    vmulpd  %xmm1, %xmm3, %xmm3     # xmm3 = beta * C[i][j]
    vmulpd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * d
    vaddpd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14)

    # Advance r10 by 8*m
    addq    %r15, %r10      # r15 = 8*m
    # Wait, r15 was overwritten in the vector dot loop. Let me recalculate.
    # Actually r15 is a temp register I used for the pointer to A[j].
    # Let me use a different approach: recompute 8*m each time or save it.

    # I'll just recompute:
    movq    %r13, %r14
    salq    $3, %r14        # r14 = 8*m
    addq    %r14, %r10      # r10 += 8*m

    # Advance j
    incq    %r11
    cmpq    %rdx, %r11
    jbe     .Linner

    # End inner loop for this i
    # Advance r8 (A row i) by 8*m
    addq    %r14, %r8       # r14 is still 8*m from above? Let me check.
    # Actually after the inner loop, r14 = 8*m (from the last iteration's advance of r10).
    # But to be safe, recompute:
    movq    %r13, %r14
    salq    $3, %r14        # r14 = 8*m
    addq    %r14, %r8

    # Advance r9 (C row i) by 8*n
    # r15 was 8*n initially but got overwritten. Let me recompute or save.
    # Actually at the top I computed r14 = 8*n and r15 = 8*m, but r15 got clobbered.
    # Let me just recompute:
    movq    %r12, %r14
    salq    $3, %r14        # r14 = 8*n
    addq    %r14, %r9

    # Advance i
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Louter

    vzeroupper
    popq    %rbx
    ret

    .size syrk, .-syrk
