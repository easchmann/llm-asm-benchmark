    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $88, %rsp

    # Constants
    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %r12          # r12 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r14          # r14 = nl

    vmovsd  %xmm0, %xmm12       # xmm12 = alpha
    vmovsd  %xmm1, %xmm13       # xmm13 = beta

    movq    %r8,  -48(%rbp)     # tmp
    movq    %r9,  -56(%rbp)     # A
    movq    16(%rbp), %rax
    movq    %rax, -64(%rbp)     # B
    movq    24(%rbp), %rax
    movq    %rax, -72(%rbp)     # C
    movq    32(%rbp), %rax
    movq    %rax, -80(%rbp)     # D

    # ========== PART 1 ==========
    xorq    %r8, %r8            # i
.P1_i:
    cmpq    %rbx, %r8
    jge     .P1_done

    # rsi = &A[i][0]
    movq    %r8, %rax
    imulq   %r13, %rax
    movq    -56(%rbp), %rsi
    leaq    (%rsi,%rax,8), %rsi

    xorq    %r10, %r10          # j
.P1_j:
    cmpq    %r12, %r10
    jge     .P1_jend

    # rdi = &tmp[i][j]
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    movq    -48(%rbp), %rdi
    leaq    (%rdi,%rax,8), %rdi

    # r11 = &B[0][j]
    movq    -64(%rbp), %r11
    leaq    (%r11,%r10,8), %r11

    # r9 = &A[i][0]  (run pointer for A, advanced through k)
    # rsi is overwritten as run pointer, so recompute cleanly:
    # we'll let rsi serve as run pointer for A, starting from &A[i][0].
    movq    %r8, %rax
    imulq   %r13, %rax
    movq    -56(%rbp), %rsi
    leaq    (%rsi,%rax,8), %rsi

    # rax = nk*8 (stride B by row)
    movq    %r13, %rax
    shlq    $3, %rax

    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0

    movq    %r13, %rcx          # k count
    testq   %rcx, %rcx
    je      .P1_store
.P1_k:
    vmovsd  (%rsi), %xmm1       # A[i][k]
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %rax, %r11
    decq    %rcx
    jnz     .P1_k

.P1_store:
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

    incq    %r10
    jmp     .P1_j
.P1_jend:
    incq    %r8
    jmp     .P1_i

.P1_done:

    # ========== PART 2 ==========
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]

    movq    -72(%rbp), %r15     # C base
    movq    -80(%rbp), %r9      # D base
    movq    -48(%rbp), %r11     # tmp base (will be reused)

    xorq    %r8, %r8            # i
.P2_i:
    cmpq    %rbx, %r8
    jge     .P2_done

    # rsi = &tmp[i][0]  (run ptr)
    movq    %r8, %rax
    imulq   %r12, %rax
    movq    -48(%rbp), %rsi
    leaq    (%rsi,%rax,8), %rsi

    # rdi = &D[i][0]
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax,8), %rdi

    xorq    %r10, %r10          # j
.P2_j:
    cmpq    %r14, %r10
    jge     .P2_jend

    # r11 = &C[0][j]   (run ptr)
    leaq    (%r15,%r10,8), %r11

    # rax = nl*8 (C row stride for fixed j)
    movq    %r14, %rax
    shlq    $3, %rax

    # reset rsi run ptr for tmp[i][0..nj-1]
    movq    %r8, %rcx
    imulq   %r12, %rcx
    movq    -48(%rbp), %rsi
    leaq    (%rsi,%rcx,8), %rsi

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r12, %rcx          # k loop over nj
    testq   %rcx, %rcx
    je      .P2_store
.P2_k:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    %rax, %r11
    decq    %rcx
    jnz     .P2_k

.P2_store:
    vmovsd  (%rdi,%r10,8), %xmm1   # D[i][j]
    vmulsd  %xmm13, %xmm1, %xmm1   # *beta
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r10,8)

    incq    %r10
    jmp     .P2_j

.P2_jend:
    incq    %r8
    jmp     .P2_i

.P2_done:

    addq    $88, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
