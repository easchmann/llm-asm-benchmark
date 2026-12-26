    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Arguments: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %r13   # r13 = m
    movq    %rdx, %r14   # r14 = C base
    # rcx = A base (unchanged)
    # xmm0 = alpha, xmm1 = beta

    # rbx = m & -4 (number of vector elements to process, multiple of 4)
    movq    %r13, %rbx
    andq    $-4, %rbx

    xorq    %rax, %rax   # rax = i

.Louter:
    cmpq    %r12, %rax
    jge     .Ldone

    # rdi = &C[i][0] = r14 + i*n*8
    movq    %r12, %rdi
    imulq   %rax, %rdi
    leaq    (%r14, %rdi), %rdi

    # rsi = &A[i][0] = rcx + i*m*8
    movq    %r13, %rsi
    imulq   %rax, %rsi
    leaq    (%rcx, %rsi), %rsi

    xorq    %r10, %r10   # r10 = j

.Linner:
    cmpq    %rax, %r10
    jg      .Lend_inner

    # r11 = &A[j][0] = rcx + j*m*8
    movq    %r13, %r11
    imulq   %r10, %r11
    leaq    (%rcx, %r11), %r11

    # Dot product of A[i] (at rsi) and A[j] (at r11)
    # Vector part: process 4 at a time for rbx elements
    vpxor   %ymm2, %ymm2, %ymm2
    movq    %rbx, %r8      # r8 = vector count (number of doubles, multiple of 4)
    movq    %rsi, %r9      # r9 = A[i] pointer

.Ldotvec:
    testq   %r8, %r8
    jle     .Ldotvec_done
    vmovupd (%r9), %ymm3
    vmovupd (%r11), %ymm4
    vmulupd %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %r9
    addq    $32, %r11
    subq    $4, %r8
    jmp     .Ldotvec
.Ldotvec_done:

    # Scalar tail for remaining elements (m % 4)
    movq    %r13, %r8       # r8 = m
    andq    $3, %r8         # r8 = m % 4
    movq    %rbx, %r9       # r9 = rbx (number of elements processed in vector part)
    # r9 = pointer to A[i] + rbx*8, r11 = pointer to A[j] + rbx*8
    # But we already advanced r9 and r11 in the vector loop, so they point past the vector part
    # Actually r9 and r11 were advanced in .Ldotvec, so they now point to A[i] + rbx*8 and A[j] + rbx*8
    # That's correct for the scalar tail

.Ldottail:
    testq   %r8, %r8
    jle     .Ldotreduce
    vmulsd  (%r9), %xmm3, %xmm3
    vmulsd  (%r11), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm3, %xmm3
    addq    $8, %r9
    addq    $8, %r11
    subq    $1, %r8
    jmp     .Ldottail
.Ldotreduce:

    # Reduce ymm2 to scalar
    # ymm2 = [d0, d1, d2, d3]
    vmovupd %ymm2, %ymm3
    vextractf128 $1, %ymm3, %xmm3   # high 128 bits: [d2, d3]
    vextractf128 $0, %ymm3, %xmm4   # low 128 bits: [d0, d1]
    vaddpd  %xmm4, %xmm3, %xmm3     # [d0+d2, d1+d3]
    vhaddpd %xmm3, %xmm3, %xmm3     # [d0+d1+d2+d3, ...]
    # Result in xmm3

    # Now: C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at rdi + j*8
    movq    %r10, %r11
    salq    $3, %r11
    leaq    (%rdi, %r11), %r11   # r11 = &C[i][j]

    # xmm3 currently holds the dot product
    vmulsd  %xmm0, %xmm3, %xmm3   # xmm3 = alpha * dot_product
    vmulsd  (%r11), %xmm1, %xmm4  # xmm4 = beta * C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4   # xmm4 = alpha*dot + beta*C[i][j]
    movsd   %xmm4, (%r11)

    addq    $1, %r10
    jmp     .Linner

.Lend_inner:
    addq    $1, %rax
    jmp     .Louter

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
