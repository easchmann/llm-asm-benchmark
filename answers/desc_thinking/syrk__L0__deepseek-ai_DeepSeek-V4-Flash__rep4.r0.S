    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    #   %rdi = n
    #   %rsi = m
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rdx = C   (pointer)
    #   %rcx = A   (pointer)

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m
    movsd %xmm0, %xmm6       # keep alpha
    movsd %xmm1, %xmm7       # keep beta

    # ---- Phase 1: scale lower triangle of C by beta ----
    xorq %r8, %r8            # i = 0
.Lscale_i:
    cmp %r12, %r8
    jge .Lscale_done
    leaq (%r8,%r8,8), %r9    # not used, just placeholder
    imulq %r12, %r9          # r9 = i*n (but actually lea wrong, easier below)
    # Better: compute row offset
    movq %r8, %r9
    imulq %r12, %r9          # r9 = i*n
    xorq %r10, %r10          # j = 0
.Lscale_j:
    cmp %r8, %r10
    jg .Lscale_j_end
    leaq (%rdx,%r9,8), %r11
    leaq (%r11,%r10,8), %r11 # ptr = C + i*n + j
    movsd (%r11), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r11)
    incq %r10
    jmp .Lscale_j
.Lscale_j_end:
    incq %r8
    jmp .Lscale_i
.Lscale_done:

    # ---- Phase 2: triple-loop updates ----
    xorq %r8, %r8            # i = 0
.Louter_i:
    cmp %r12, %r8
    jge .Louter_done

    # compute i*m offset for A
    movq %r8, %r9
    imulq %r13, %r9          # r9 = i*m
    leaq (%rcx,%r9,8), %r14  # r14 = &A[i*m]

    xorq %r10, %r10          # k = 0
.Lkloop:
    cmp %r13, %r10
    jge .Louter_i_next

    # load A[i*m + k]
    movsd (%r14,%r10,8), %xmm4   # xmm4 = A[i*m+k]

    # Now inner j loop (j=0..i)
    movq %r8, %r15          # r15 = i (upper bound for j)
    xorq %r11, %r11          # j = 0

.Ljloop:
    cmp %r15, %r11
    jg .Ljloop_end

    # address of C[i*n+j]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r11, %rax
    leaq (%rdx,%rax,8), %rbx   # rbx = &C[i*n+j]

    # address of A[j*m+k]
    movq %r11, %rax
    imulq %r13, %rax
    addq %r10, %rax
    leaq (%rcx,%rax,8), %rsi   # rsi = &A[j*m+k]

    # tmp = alpha * A[i*m+k] * A[j*m+k]
    movsd (%rsi), %xmm0
    mulsd %xmm4, %xmm0
    mulsd %xmm6, %xmm0

    # C[i*n+j] += tmp
    movsd (%rbx), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx)

    incq %r11
    jmp .Ljloop

.Ljloop_end:
    incq %r10
    jmp .Lkloop

.Louter_i_next:
    incq %r8
    jmp .Louter_i

.Louter_done:

    # Restore callee-saved regs
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
