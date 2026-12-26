.globl syrk
.type syrk, @function
.text

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movq    %r8, %r14       # r14 = C
    movq    %r9, %r15       # r15 = A

    # Local space
    subq    $48, %rsp

    # Store alpha and beta on stack
    movsd   %xmm0, -72(%rbp)   # alpha
    movsd   %xmm1, -80(%rbp)   # beta
    # -88(%rbp) will hold s = alpha * buf[i]

    # Allocate buffer for one column of A (n doubles, 32-byte aligned)
    movq    %r12, %rax
    shlq    $3, %rax
    addq    $31, %rax
    andq    $-32, %rax
    subq    %rax, %rsp
    movq    %rsp, %r10      # r10 -> buf[0..n-1]

    # Phase 1: Scale lower triangle of C by beta
    xorl    %eax, %eax
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    # r8 = &C[i*n]
    movq    %rax, %r8
    imulq   %r12, %r8
    leaq    (%r14, %r8, 8), %r8

    # count = i + 1
    movq    %rax, %rcx
    incq    %rcx

    movq    %r8, %rdx            # rdx = C row pointer
    movq    %rcx, %rbx
    shrq    $3, %rbx             # rbx = count / 8
    movq    %rcx, %r9
    andq    $7, %r9              # r9 = count % 8

    vbroadcastsd -80(%rbp), %ymm0   # ymm0 = beta

    testq   %rbx, %rbx
    jz      .Lp1_tail
.Lp1_vec:
    vmulpd  (%rdx), %ymm0, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $64, %rdx
    decq    %rbx
    jnz     .Lp1_vec
.Lp1_tail:
    testq   %r9, %r9
    jz      .Lp1_next_i
.Lp1_tail_loop:
    movsd   (%rdx), %xmm1
    mulsd   -80(%rbp), %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %r9
    jnz     .Lp1_tail_loop
.Lp1_next_i:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # Phase 2: C += alpha * A * A^T (lower triangle only)
    xorl    %eax, %eax          # k = 0
.Lp2_k:
    cmpq    %r13, %rax
    jge     .Lp2_done

    # Load column k of A into buf: buf[i] = A[i*m + k]
    xorl    %ecx, %ecx
.Lp2_load:
    cmpq    %r12, %rcx
    jge     .Lp2_load_done
    movq    %rcx, %r8
    imulq   %r13, %r8           # r8 = i * m
    addq    %rax, %r8           # r8 = i * m + k
    leaq    (%r15, %r8, 8), %r8  # r8 = &A[i*m + k]
    movsd   (%r8), %xmm0
    movsd   %xmm0, (%r10, %rcx, 8)
    incq    %rcx
    jmp     .Lp2_load
.Lp2_load_done:

    # For each row i: C[i*n+j] += s * buf[j], j=0..i
    xorl    %ecx, %ecx
.Lp2_i:
    cmpq    %r12, %rcx
    jge     .Lp2_k_next

    # s = alpha * buf[i]
    movsd   (%r10, %rcx, 8), %xmm0
    mulsd   -72(%rbp), %xmm0
    movsd   %xmm0, -88(%rbp)

    # r8 = &C[i*n]
    movq    %rcx, %r8
    imulq   %r12, %r8
    leaq    (%r14, %r8, 8), %r8

    # count = i + 1
    movq    %rcx, %r9
    incq    %r9

    movq    %r8, %rdx           # rdx = C row pointer
    movq    %r10, %r11          # r11 = buf pointer

    movq    %r9, %rbx
    shrq    $3, %rbx            # rbx = full 8-groups
    movq    %r9, %r8
    andq    $7, %r8             # r8 = tail

    vbroadcastsd -88(%rbp), %ymm0   # ymm0 = s

    testq   %rbx, %rbx
    jz      .Lp2_tail
.Lp2_vec:
    vmulpd  (%r11), %ymm0, %ymm1
    vaddpd  (%rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $64, %r11
    addq    $64, %rdx
    decq    %rbx
    jnz     .Lp2_vec
.Lp2_tail:
    testq   %r8, %r8
    jz      .Lp2_next_i
    movsd   -88(%rbp), %xmm2
.Lp2_tail_loop:
    movsd   (%r11), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   (%rdx), %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    movsd   %xmm3, (%rdx)
    addq    $8, %r11
    addq    $8, %rdx
    decq    %r8
    jnz     .Lp2_tail_loop
.Lp2_next_i:
    incq    %rcx
    jmp     .Lp2_i
.Lp2_k_next:
    incq    %rax
    jmp     .Lp2_k
.Lp2_done:

    vzeroupper

    # Epilogue
    # Free the buffer (rsp is still pointing to it)
    movq    %r12, %rax
    shlq    $3, %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    %rax, %rsp

    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
