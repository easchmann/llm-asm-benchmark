    .text
    .globl syrk
    .type syrk, @function
syrk:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          # n
    mov    %rsi, %r13          # m
    mov    %rdx, %r14          # C
    mov    %rcx, %r15          # A

    movsd  %xmm0, %xmm2        # alpha
    movsd  %xmm1, %xmm3        # beta

    xor    %r10, %r10          # i = 0
.Lloop_i:
    cmp    %r12, %r10
    jge    .Lend_i

    # Compute C_row = C + i*n
    mov    %r10, %rax
    imul   %r12, %rax
    lea    (%r14,%rax,8), %rbx # rbx = &C[i][0]

    # Compute A_i = A + i*m
    mov    %r10, %rax
    imul   %r13, %rax
    lea    (%r15,%rax,8), %rdx # rdx = &A[i][0]

    # Scale lower-triangular entries: for j=0..i
    xor    %r11, %r11          # j = 0
.Lscale_j:
    cmp    %r10, %r11
    jg     .Lscale_done
    movsd  (%rbx,%r11,8), %xmm4
    mulsd  %xmm3, %xmm4        # *= beta
    movsd  %xmm4, (%rbx,%r11,8)
    inc    %r11
    jmp    .Lscale_j
.Lscale_done:

    # k loop
    xor    %rbp, %rbp          # k = 0
.Lloop_k:
    cmp    %r13, %rbp
    jge    .Lend_k

    movsd  (%rdx,%rbp,8), %xmm5   # a_ik = A[i][k]

    xor    %r11, %r11          # j = 0
.Lloop_j:
    cmp    %r10, %r11
    jg     .Lend_j

    # Load A[j][k]
    mov    %r11, %rax
    imul   %r13, %rax          # j*m
    lea    (%r15,%rax,8), %rcx # rcx = &A[j][0]
    movsd  (%rcx,%rbp,8), %xmm6 # a_jk = A[j][k]

    # C[i][j] += alpha * a_ik * a_jk
    movsd  (%rbx,%r11,8), %xmm7
    mulsd  %xmm5, %xmm6        # a_ik * a_jk
    mulsd  %xmm2, %xmm6        # alpha * ...
    addsd  %xmm6, %xmm7
    movsd  %xmm7, (%rbx,%r11,8)

    inc    %r11
    jmp    .Lloop_j
.Lend_j:

    inc    %rbp
    jmp    .Lloop_k
.Lend_k:

    inc    %r10
    jmp    .Lloop_i
.Lend_i:

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size syrk, .-syrk
