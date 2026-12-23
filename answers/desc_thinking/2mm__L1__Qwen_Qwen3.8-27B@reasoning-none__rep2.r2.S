    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Arguments (System V x86-64):
    #   %rdi = ni
    #   %rsi = nj
    #   %rdx = nk
    #   %rcx = nl
    #   %r8  = alpha (double in lower 64 bits)
    #   %r9  = beta  (double in lower 64 bits)
    #   stack: tmp, A, B, C, D (in that order)

    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save alpha and beta to stack
    subq $32, %rsp
    movq %r8, -8(%rsp)     # alpha
    movq %r9, -16(%rsp)    # beta

    # Load pointer arguments from stack
    # After push rbp, rsp points to saved rbp
    # Original %rsp + 8 = tmp, +16 = A, +24 = B, +32 = C, +40 = D
    # %rbp = original rsp + 8 (since we did push rbp then mov rsp,rbp)
    # So: %rbp + 0 = saved rbp (original rsp)
    #     %rbp + 8 = tmp
    #     %rbp + 16 = A
    #     %rbp + 24 = B
    #     %rbp + 32 = C
    #     %rbp + 40 = D
    movq 8(%rbp), %r10      # tmp
    movq 16(%rbp), %r11     # A
    movq 24(%rbp), %r12     # B  -- wait, r12 is for dimension. Let me use different regs.

    # Let me redo this carefully. I'll use specific registers.
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl
    # %r10 = tmp ptr
    # %r11 = A ptr
    # %rbx = B ptr
    # %r8  = C ptr  (but r8 was used... let me save it differently)
    # %r9  = D ptr

    # Actually, let me just reload the pointers properly.
    # After `subq $32, %rsp`, the stack frame is:
    # %rbp -> saved rbp
    # %rsp+0 to %rsp+31: our local area (alpha at -8(%rsp) relative to old rsp... wait)

    # Let me restart the register allocation more carefully.

    # Reload pointers from the stack (original argument positions)
    # %rbp holds the value of rsp after `push %rbp`, which is original_rsp + 8.
    # The original arguments on stack (before the function prologue) were at:
    #   orig_rsp + 8  : tmp
    #   orig_rsp + 16 : A
    #   orig_rsp + 24 : B
    #   orig_rsp + 32 : C
    #   orig_rsp + 40 : D
    # And %rbp = orig_rsp + 8, so:
    #   tmp at %rbp + 0
    #   A   at %rbp + 8
    #   B   at %rbp + 16
    #   C   at %rbp + 24
    #   D   at %rbp + 32

    movq 0(%rbp), %r10      # tmp
    movq 8(%rbp), %r11      # A
    movq 16(%rbp), %rbx     # B
    movq 24(%rbp), %r8      # C
    movq 32(%rbp), %r9      # D

    # Save dimensions
    # We lost the original %rdi, %rsi, %rdx, %rcx because we overwrote them? 
    # No! We didn't overwrite them yet. But wait, in my previous attempt I did.
    # Actually, %rdi, %rsi, %rdx, %rcx still hold ni, nj, nk, nl respectively
    # because I haven't modified them yet in this revised version.
    movq %rdi, %r12         # ni
    movq %rsi, %r13         # nj
    movq %rdx, %r14         # nk
    movq %rcx, %r15         # nl

    # -----------------------------------------------------------
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # -----------------------------------------------------------

    xorl %edi, %edi         # i = 0

.phase1_i:
    cmpq %r12, %rdi
    jae .phase1_done

    # Pointers to A[i] and tmp[i]
    movq %rdi, %rax
    imulq %r14, %rax           # rax = i * nk
    leaq (%r11,%rax,8), %rax   # rax = &A[i][0]

    movq %rdi, %rcx
    imulq %r13, %rcx           # rcx = i * nj
    leaq (%r10,%rcx,8), %rcx   # rcx = &tmp[i][0]

    xorl %esi, %esi            # j = 0

.phase1_j:
    cmpq %r13, %rsi
    jae .phase1_next_i

    # Compute dot product of A[i,*] and B[*,j]
    xorpd %xmm0, %xmm0        # accumulator = 0
    xorl %edx, %edx           # k = 0

.phase1_k:
    cmpq %r14, %rdx
    jae .phase1_k_done

    # Load A[i*nk + k]
    movsd (%rax,%rdx,8), %xmm1

    # Load B[k*nj + j]
    movq %rdx, %r11
    imulq %r13, %r11           # r11 = k * nj
    leaq (%r11,%rsi), %r11     # r11 = k*nj + j
    leaq (%rbx,%r11,8), %r11   # r11 = &B[k*nj+j]
    movsd (%r11), %xmm2        # xmm2 = B[k][j]

    mulsd %xmm1, %xmm2         # xmm2 = A[i][k] * B[k][j]
    addsd %xmm2, %xmm0         # accumulate

    incq %rdx
    jmp .phase1_k

.phase1_k_done:
    # Multiply by alpha
    movsd -8(%rsp), %xmm1      # xmm1 = alpha
    mulsd %xmm1, %xmm0         # xmm0 = alpha * sum

    # Store to tmp[i*nj + j]
    movsd %xmm0, (%rcx,%rsi,8)

    incq %rsi
    jmp .phase1_j

.phase1_next_i:
    incq %rdi
    jmp .phase1_i

.phase1_done:
    # -----------------------------------------------------------
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # -----------------------------------------------------------

    xorl %edi, %edi            # i = 0

.phase2_i:
    cmpq %r12, %rdi
    jae .phase2_done

    # Pointers to tmp[i] and D[i]
    movq %rdi, %rax
    imulq %r13, %rax           # rax = i * nj
    leaq (%r10,%rax,8), %rax   # rax = &tmp[i][0]

    movq %rdi, %rcx
    imulq %r15, %rcx           # rcx = i * nl
    leaq (%r9,%rcx,8), %rcx    # rcx = &D[i][0]

    xorl %esi, %esi            # j = 0

.phase2_j:
    cmpq %r15, %rsi
    jae .phase2_next_i

    # Compute dot product of tmp[i,*] and C[*,j]
    xorpd %xmm0, %xmm0        # accumulator = 0
    xorl %edx, %edx           # k = 0

.phase2_k:
    cmpq %r13, %rdx
    jae .phase2_k_done

    # Load tmp[i*nj + k]
    movsd (%rax,%rdx,8), %xmm1

    # Load C[k*nl + j]
    movq %rdx, %r11
    imulq %r15, %r11           # r11 = k * nl
    leaq (%r11,%rsi), %r11     # r11 = k*nl + j
    leaq (%r8,%r11,8), %r11    # r11 = &C[k*nl+j]
    movsd (%r11), %xmm2        # xmm2 = C[k][j]

    mulsd %xmm1, %xmm2         # xmm2 = tmp[i][k] * C[k][j]
    addsd %xmm2, %xmm0         # accumulate

    incq %rdx
    jmp .phase2_k

.phase2_k_done:
    # D[i][j] = beta * D[i][j] + sum
    movsd (%rcx,%rsi,8), %xmm1  # xmm1 = D[i][j]

    movsd -16(%rsp), %xmm2      # xmm2 = beta
    mulsd %xmm2, %xmm1           # xmm1 = beta * D[i][j]
    addsd %xmm0, %xmm1           # xmm1 = beta*D[i][j] + sum

    movsd %xmm1, (%rcx,%rsi,8)  # store back

    incq %rsi
    jmp .phase2_j

.phase2_next_i:
    incq %rdi
    jmp .phase2_i

.phase2_done:
    # Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
