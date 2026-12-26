    .text
    .globl mm3
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes), stack args at:
    # 56=A, 64=B, 72=F, 80=C, 88=D, 96=G

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbx          # nm
    movq    %r9,  %rbp          # E

    vzeroupper

    # ---- Part 1: E = A * B ----
    # A: ni x nk (rsp+56), B: nk x nj (rsp+64), E: ni x nj (%rbp)
    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    %rbp, %rdx
    movq    %r12, %rcx          # ni
    movq    %r13, %r8           # nj
    movq    %r14, %r9           # nk
    call    matmul

    # ---- Part 2: F = C * D ----
    # C: nj x nm (rsp+80), D: nm x nl (rsp+88), F: nj x nl (rsp+72)
    movq    80(%rsp), %rdi
    movq    88(%rsp), %rsi
    movq    72(%rsp), %rdx
    movq    %r13, %rcx          # nj
    movq    %r15, %r8           # nl
    movq    %rbx, %r9           # nm
    call    matmul

    # ---- Part 3: G = E * F ----
    # E: ni x nj (%rbp), F: nj x nl (rsp+72), G: ni x nl (rsp+96)
    movq    %rbp, %rdi
    movq    72(%rsp), %rsi
    movq    96(%rsp), %rdx
    movq    %r12, %rcx          # ni
    movq    %r15, %r8           # nl
    movq    %r13, %r9           # nj
    call    matmul

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

# matmul: C = A * B, all row-major
# rdi = A (n x k), rsi = B (k x m), rdx = C (n x m)
# rcx = n, r8 = m, r9 = k
# C[i][j] = sum_{l=0}^{k-1} A[i][l] * B[l][j]
matmul:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10          # A base
    movq    %rsi, %r11          # B base
    movq    %rdx, %r12          # C base
    movq    %rcx, %r13          # n
    movq    %r8,  %r14          # m
    movq    %r9,  %r15          # k

    xorq    %rax, %rax          # i = 0
.i_loop:
    cmpq    %r13, %rax
    jge     .mm_done

    # rbp = &A[i][0] = A + (i*k)*8
    movq    %rax, %rbp
    imulq   %r15, %rbp
    leaq    (%r10, %rbp, 8), %rbp

    xorq    %rcx, %rcx          # j = 0
.j_loop:
    cmpq    %r14, %rcx
    jge     .i_next

    vpxor   %xmm0, %xmm0, %xmm0 # acc = 0.0

    # rbx = &B[0][j] = B + j*8
    leaq    (%r11, %rcx, 8), %rbx

    movq    %rbp, %rdx          # rdx = &A[i][l]
    xorq    %r8, %r8            # l = 0

.k_loop:
    cmpq    %r15, %r8
    jge     .k_done

    vmovsd  (%rdx), %xmm1       # A[i][l]
    vmovsd  (%rbx), %xmm2       # B[l][j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rdx            # advance A row pointer
    leaq    (%rbx, %r14, 8), %rbx   # advance B column pointer by m doubles

    incq    %r8
    jmp     .k_loop

.k_done:
    # C[i][j] = C + (i*m + j)*8
    movq    %rax, %rdx
    imulq   %r14, %rdx
    addq    %rcx, %rdx
    vmovsd  %xmm0, (%r12, %rdx, 8)

    incq    %rcx
    jmp     .j_loop

.i_next:
    incq    %rax
    jmp     .i_loop

.mm_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
