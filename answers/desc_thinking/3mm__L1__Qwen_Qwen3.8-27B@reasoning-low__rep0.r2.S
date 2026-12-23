.file   "mm3.S"
.text
.globl  mm3
.type   mm3, @function

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    # Save all parameters to local stack space
    movq    %rdi, 0(%rsp)        # ni
    movq    %rsi, 8(%rsp)        # nj
    movq    %rdx, 16(%rsp)       # nk
    movq    %rcx, 24(%rsp)       # nl
    movq    %r8, 32(%rsp)        # nm
    movq    %r9, 40(%rsp)        # E
    movq    152(%rsp), %rax
    movq    %rax, 48(%rsp)       # A
    movq    160(%rsp), %rax
    movq    %rax, 56(%rsp)       # B
    movq    168(%rsp), %rax
    movq    %rax, 64(%rsp)       # F
    movq    176(%rsp), %rax
    movq    %rax, 72(%rsp)       # C
    movq    184(%rsp), %rax
    movq    %rax, 80(%rsp)       # D
    movq    192(%rsp), %rax
    movq    %rax, 88(%rsp)       # G

    # === Multiply 1: E = A * B  (ni x nk) * (nk x nj) = (ni x nj) ===
    movq    0(%rsp),  %r12       # m = ni
    movq    8(%rsp),  %r13       # n = nj
    movq    16(%rsp), %r14       # k = nk
    movq    48(%rsp), %r15       # ptrA = A
    movq    56(%rsp), %rbx       # ptrB = B
    movq    40(%rsp), %r11       # ptrC = E
    call    .Lmmul

    # === Multiply 2: F = C * D  (nj x nm) * (nm x nl) = (nj x nl) ===
    movq    8(%rsp),  %r12       # m = nj
    movq    24(%rsp), %r13       # n = nl
    movq    32(%rsp), %r14       # k = nm
    movq    72(%rsp), %r15       # ptrA = C
    movq    80(%rsp), %rbx       # ptrB = D
    movq    64(%rsp), %r11       # ptrC = F
    call    .Lmmul

    # === Multiply 3: G = E * F  (ni x nj) * (nj x nl) = (ni x nl) ===
    movq    0(%rsp),  %r12       # m = ni
    movq    24(%rsp), %r13       # n = nl
    movq    8(%rsp),  %r14       # k = nj
    movq    40(%rsp), %r15       # ptrA = E
    movq    64(%rsp), %rbx       # ptrB = F
    movq    88(%rsp), %r11       # ptrC = G
    call    .Lmmul

    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ---------------------------------------------------------------------------
# .Lmmul: C(m x n) = A(m x k) * B(k x n), all row-major
#   %r12 = m, %r13 = n, %r14 = k
#   %r15 = ptrA, %rbx = ptrB, %r11 = ptrC
# Clobbers: %rax, %rcx, %rdx, %rsi, %rdi, %rbp, %r8, %r9, %r10
# ---------------------------------------------------------------------------
.Lmmul:
    movq    %r14, %r8
    shlq    $3, %r8              # r8 = k*8  (row stride of A)
    movq    %r13, %r9
    shlq    $3, %r9              # r9 = n*8  (row stride of B and C)
    movq    %r15, %r10           # r10 = pointer to current row of A
    movq    %r11, %rdi           # rdi = pointer to current row of C
    xorl    %eax, %eax           # i = 0

.LLmi:
    cmpq    %r12, %rax
    jae     .LLmdone
    xorl    %ecx, %ecx           # j = 0

.LLmj:
    cmpq    %r13, %rcx
    jae     .LLmi_next

    # --- inner dot product: sum_{k} A[i][k] * B[k][j] ---
    xorpd   %xmm0, %xmm0         # accumulator = 0
    movq    %r10, %rsi           # rsi = &A[i][0]
    movq    %rcx, %rbp
    shlq    $3, %rbp
    addq    %rbx, %rbp           # rbp = &B[0][j]
    movq    %r14, %rdx           # rdx = k (inner loop count)

.LLinner:
    movsd   (%rsi), %xmm1        # xmm1 = A[i][k_idx]
    mulsd   (%rbp), %xmm1        # xmm1 = A[i][k_idx] * B[k_idx][j]
    addsd   %xmm1, %xmm0         # sum += product
    addq    $8, %rsi             # next element in A row
    addq    %r9, %rbp            # next element in B column (stride n*8)
    decq    %rdx
    jne     .LLinner

    movsd   %xmm0, (%rdi, %rcx, 8)  # C[i][j] = sum
    incq    %rcx
    jmp     .LLmj

.LLmi_next:
    addq    %r8, %r10            # advance A row pointer
    addq    %r9, %rdi            # advance C row pointer
    incq    %rax
    jmp     .LLmi

.LLmdone:
    ret

.size mm3, . - mm3
