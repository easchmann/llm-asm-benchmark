# mm2: D = alpha * A*B*C + beta * D
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch), row-major
# GNU assembler, AT&T syntax, System V AMD64

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    # Local slots:
    #   (%rsp)      = ni
    #   8(%rsp)     = nl
    #   16(%rsp)    = beta
    # Stack args (after 6 pushes + 32-byte frame, entry rsp = rsp + 80):
    #   tmp = 88(%rsp), A = 96(%rsp), B = 104(%rsp), C = 112(%rsp), D = 120(%rsp)
    mov    %rdi, (%rsp)          # ni
    mov    %rcx, 8(%rsp)         # nl
    movsd  %xmm1, 16(%rsp)       # beta

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B   (accumulate plain A*B, scale by alpha)
    # ------------------------------------------------------------------
    mov    (%rsp), %r12          # ni loop counter
    mov    %rsi, %r13            # nj
    mov    %rdx, %r14            # nk
    mov    88(%rsp), %rbx        # tmp base (row-pointer, advances)
    mov    96(%rsp), %rbp        # A base (row-pointer, advances)
    mov    104(%rsp), %r15       # B base (constant)

.Lloop_i1:
    # zero the current tmp row (nj doubles)
    mov    %rbx, %rdi
    xor    %eax, %eax
    mov    %r13, %rcx
.Lzero1:
    mov    %rax, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jne    .Lzero1

    # k-loop: tmp[i][j] += A[i][k] * B[k][j]
    mov    %rbp, %rsi            # pointer to A[i][k]
    mov    %r15, %r8             # pointer to row k of B
    mov    %r14, %r9             # k counter
.Lloop_k1:
    movsd  (%rsi), %xmm2         # a = A[i][k]
    mov    %rbx, %rdi            # tmp row start
    mov    %r13, %rcx            # j counter
    mov    %r8, %r10             # pointer to B[k][j]
.Lloop_j1:
    movsd  (%r10), %xmm3         # b = B[k][j]
    mulsd  %xmm2, %xmm3          # a*b
    addsd  (%rdi), %xmm3         # += tmp[i][j]
    movsd  %xmm3, (%rdi)
    add    $8, %rdi
    add    $8, %r10
    dec    %rcx
    jne    .Lloop_j1
    add    $8, %rsi              # next A element
    lea    (%r8,%r13,8), %r8     # next B row (stride nj)
    dec    %r9
    jne    .Lloop_k1

    # scale the tmp row by alpha
    mov    %rbx, %rdi
    mov    %r13, %rcx
.Lloop_alpha:
    movsd  (%rdi), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  %xmm2, (%rdi)
    add    $8, %rdi
    dec    %rcx
    jne    .Lloop_alpha

    lea    (%rbx,%r13,8), %rbx   # next tmp row
    lea    (%rbp,%r14,8), %rbp   # next A row
    dec    %r12
    jne    .Lloop_i1

    # ------------------------------------------------------------------
    # Phase 2: D = tmp * C + beta * D
    # ------------------------------------------------------------------
    mov    (%rsp), %r12          # ni loop counter
    mov    8(%rsp), %r14         # nl
    mov    88(%rsp), %rbx        # tmp base (row-pointer, advances)
    mov    112(%rsp), %r15       # C base (constant)
    mov    120(%rsp), %rbp       # D base (row-pointer, advances)
    movsd  16(%rsp), %xmm4       # beta

.Lloop_i2:
    mov    %rbp, %r9             # pointer to D[i][l]
    mov    %r15, %r11            # pointer to C[0][l] (l = 0)
    mov    %rbx, %rdi            # tmp row start (fixed for this i)
    mov    %r14, %r10            # l counter
.Lloop_l2:
    pxor   %xmm2, %xmm2          # sum = 0
    mov    %rdi, %rsi            # pointer to tmp[i][j]
    mov    %r11, %r8             # pointer to C[j][l]
    mov    %r13, %rcx            # j counter
.Lloop_j2:
    movsd  (%rsi), %xmm3         # tmp[i][j]
    mulsd  (%r8), %xmm3          # * C[j][l]
    addsd  %xmm3, %xmm2          # sum +=
    add    $8, %rsi
    lea    (%r8,%r14,8), %r8     # next C element (column stride nl)
    dec    %rcx
    jne    .Lloop_j2
    # D[i][l] = beta * D[i][l] + sum
    movsd  (%r9), %xmm3
    mulsd  %xmm4, %xmm3
    addsd  %xmm2, %xmm3
    movsd  %xmm3, (%r9)
    add    $8, %r9               # next D element in row
    add    $8, %r11              # next C column (l++)
    dec    %r10
    jne    .Lloop_l2

    lea    (%rbx,%r13,8), %rbx   # next tmp row
    lea    (%rbp,%r14,8), %rbp   # next D row
    dec    %r12
    jne    .Lloop_i2

    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
