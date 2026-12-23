# syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k] for j<=i
# C is n x n row-major, A is n x m row-major
# System V calling convention:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

.text
.globl syrk
.type syrk, @function

syrk:
    # Prologue: save caller-saved registers and set up stack
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Parameters:
    # %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta
    # %rdx = C, %rcx = A

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = m
    movq    %rdx, %r13          # r13 = C base
    movq    %rcx, %r14          # r14 = A base

    # alpha in xmm0, beta in xmm1
    # Save alpha and beta to stack since we might clobber
    movsd   %xmm0, -8(%rbp)     # save alpha
    movsd   %xmm1, -16(%rbp)    # save beta

    # If m == 0, just scale C by beta in lower triangle
    testq   %r12, %r12
    jz      .Lscale_only

.Lrow_loop:
    movq    %rbx, %r15          # r15 = i (row index, count down)
    testq   %r15, %r15
    jle     .Ldone

.Lrow:
    # i = r15 - 1
    decq    %r15
    movq    %r15, %r14_tmp      # r14 = i

    # Pointer to C[i]: C[i*n + 0]
    # C base + i * n * 8
    movq    %r13, %r14
    imulq   %rbx, %r14
    addq    %r14, %r13_tmp
    # Wait, let me redo this more carefully.

    # Let me restructure. We need:
    # For each i from 0 to n-1:
    #   For each j from 0 to i:
    #     C[i][j] = beta*C[i][j] + alpha * dot(A[i], A[j])

    # i is stored in a register. Let's use r14 for i.
    # For row i:
    #   A_i = A + i * m * 8
    #   C_i = C + i * n * 8
    #   For j from 0 to i:
    #     A_j = A + j * m * 8
    #     dot = sum_{k=0}^{m-1} A_i[k] * A_j[k]
    #     C[i][j] = beta * C[i][j] + alpha * dot

    # Let's restart with cleaner register allocation:
    # rbx = n
    # r12 = m
    # r13 = C base
    # r14 = A base
    # Stack: alpha, beta
    # r15 = i (outer loop)
    # rax = j (inner loop)
    # rdx = k (dot product loop)
    # xmm0 = running dot product
    # xmm1 = A_i[k]
    # xmm2 = A_j[k]
    # xmm3 = alpha (reloaded each row)
    # xmm4 = beta (reloaded each row)

    # Let me rewrite more carefully.

    # Actually, let me just write it out properly from scratch.

    # I'll reorganize the code. Let me start fresh in the logic.

    # For i = 0 to n-1:
    #   Ci = C + i*n
    #   Ai = A + i*m
    #   Load alpha, beta
    #   For j = 0 to i:
    #     Aj = A + j*m
    #     Compute dot = sum_k Ai[k]*Aj[k]
    #     C[i][j] = beta*C[i][j] + alpha*dot

    # Registers:
    # rbx = n
    # r12 = m
    # r13 = C
    # r14 = A
    # r15 = i
    # rax = j
    # rdx = k
    # rcx = temp (pointer arithmetic)

    # Let me rewrite the whole function body cleanly.

    # Since I already pushed stuff, let me just restart the logic.
    # The current state after the pushes and saves:
    # rbx = n, r12 = m, r13 = C, r14 = A
    # alpha at -8(%rbp), beta at -16(%rbp)

    # Outer loop: i from n-1 down to 0 (or 0 to n-1, either way)
    # Let's do i from 0 to n-1.

    movq    $0, %r15            # i = 0

.Louter:
    cmpq    %rbx, %r15
    jge     .Ldone

    # i = r15
    # Ci = C + i * n * 8
    # Ai = A + i * m * 8

    # Compute Ci
    movq    %r15, %rcx
    imulq   %rbx, %rcx          # rcx = i * n
    movq    %r13, %rax
    shlq    $3, %rcx
    addq    %rcx, %rax          # rax = Ci

    # Compute Ai
    movq    %r15, %rcx
    imulq   %r12, %rcx          # rcx = i * m
    movq    %r14, %rcx          # Wait, I need A + i*m*8
    # Let me redo:
    movq    %r14, %rcx
    movq    %r15, %r8
    imulq   %r12, %r8           # r8 = i * m
    shlq    $3, %r8
    addq    %r8, %rcx           # rcx = Ai

    # Load alpha and beta
    movsd   -8(%rbp), %xmm0     # xmm0 = alpha
    movsd   -16(%rbp), %xmm1    # xmm1 = beta

    # Inner loop: j from 0 to i
    movq    $0, %rax            # j = 0

.Linner:
    cmpq    %r15, %rax
    jg      .Lnext_i

    # j = rax
    # Aj = A + j * m * 8
    movq    %r14, %rdx
    movq    %rax, %r8
    imulq   %r12, %r8           # r8 = j * m
    shlq    $3, %r8
    addq    %r8, %rdx           # rdx = Aj

    # Compute dot product: sum_{k=0}^{m-1} Ai[k] * Aj[k]
    # Ai is at rax? No, Ai was computed into... let me save it.
    # Hmm, I need Ai pointer. Let me recompute or save.

    # Let me save Ai in a register. I'll recompute Ai for each i once.
    # Actually, I computed Ai into rcx above. But I then reused rcx.
    # Let me restructure: save Ai in a dedicated register.

    # Let me just use a cleaner approach. I'll store pointers.

    # Actually, let me rewrite the entire function body from the .Lrow_loop label.

    jmp .Lrewrite

.Lscale_only:
    # m == 0: C[i][j] = beta * C[i][j] for j <= i
    movsd   -16(%rbp), %xmm0    # beta
    movq    $0, %r15            # i = 0

.Lscale_outer:
    cmpq    %rbx, %r15
    jge     .Lscale_done

    movq    %r15, %rcx
    imulq   %rbx, %rcx
    shlq    $3, %rcx
    addq    %r13, %rcx          # rcx = Ci

    movq    %r15, %rax          # j = 0

.Lscale_inner:
    cmpq    %r15, %rax
    jg      .Lscale_next_i

    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    incq    %rax
    jmp     .Lscale_inner

.Lscale_next_i:
    incq    %r15
    jmp     .Lscale_outer

.Lscale_done:
    jmp     .Lepilogue

.Lrewrite:
    # Fresh start for the main computation
    # rbx = n, r12 = m, r13 = C, r14 = A
    # alpha at -8(%rbp), beta at -16(%rbp)

    movq    $0, %r15            # i = 0

.Lmain_outer:
    cmpq    %rbx, %r15
    jge     .Lmain_done

    # i = r15
    # Ai = A + i * m * 8
    movq    %r14, %rax
    movq    %r15, %r8
    imulq   %r12, %r8
    shlq    $3, %r8
    addq    %r8, %rax           # rax = Ai

    # Ci = C + i * n * 8
    movq    %r13, %rcx
    movq    %r15, %r8
    imulq   %rbx, %r8
    shlq    $3, %r8
    addq    %r8, %rcx           # rcx = Ci

    # Load alpha and beta
    movsd   -8(%rbp), %xmm0     # xmm0 = alpha
    movsd   -16(%rbp), %xmm1    # xmm1 = beta

    # j = 0
    movq    $0, %rdx            # rdx = j

.Lmain_inner:
    cmpq    %r15, %rdx
    jg      .Lmain_next_i

    # j = rdx
    # Aj = A + j * m * 8
    movq    %r14, %r8
    movq    %rdx, %r9
    imulq   %r12, %r9
    shlq    $3, %r9
    addq    %r9, %r8            # r8 = Aj

    # Dot product: sum_k Ai[k] * Aj[k]
    # Ai = rax, Aj = r8, k from 0 to m-1
    # r12 = m
    xorpd   %xmm2               # xmm2 = 0.0 (accumulator)
    xorq    %r9                 # k = 0

.Ldot:
    cmpq    %r12, %r9
    jge     .Ldot_done

    movsd   (%rax,%r9,8), %xmm3
    movsd   (%r8,%r9,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r9
    jmp     .Ldot

.Ldot_done:
    # xmm2 = dot product
    # C[i][j] is at Ci + j * 8
    # Ci = rcx, j = rdx
    movq    %rcx, %r9
    movq    %rdx, %r10
    imulq   $8, %r10
    addq    %r10, %r9           # r9 = &C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * dot
    movsd   (%r9), %xmm3
    mulsd   %xmm1, %xmm3        # xmm3 = beta * C[i][j]
    mulsd   %xmm0, %xmm2        # xmm2 = alpha * dot
    addsd   %xmm3, %xmm2        # xmm2 = beta*C[i][j] + alpha*dot
    movsd   %xmm2, (%r9)

    incq    %rdx
    jmp     .Lmain_inner

.Lmain_next_i:
    incq    %r15
    jmp     .Lmain_outer

.Lmain_done:
    jmp     .Lepilogue

.Ldone:
    jmp     .Lepilogue

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
