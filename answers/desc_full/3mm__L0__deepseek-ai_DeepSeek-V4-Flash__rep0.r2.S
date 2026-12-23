.text
.globl mm3
mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp          # align stack and save pointers

    # Save loop counters in callee-saved registers
    movq %rdi, %r14         # ni
    movq %rsi, %r15         # nj
    movq %rdx, %r12         # nk
    movq %rcx, %r13         # nl

    # Load pointer arguments from stack (after return address + saved rbp)
    movq 16(%rbp), %r8      # E
    movq 24(%rbp), %r9      # A
    movq 32(%rbp), %r10     # B
    movq 40(%rbp), %r11     # F
    movq 48(%rbp), %rbx     # C
    movq 56(%rbp), %rcx     # D
    movq 64(%rbp), %rax     # G
    movq %r8, (%rsp)        # save E pointer
    movq %r9, 8(%rsp)       # save A pointer

    # Swap registers: use rbx for C, rcx for D, r11 for F
    # We need F later, so keep it in r11

    # ---- Compute E = A * B (ni x nj) ----
    xorq %r8, %r8           # i = 0
.L1_i:
    cmpq %r14, %r8
    jge .L1_done
    xorq %r9, %r9           # j = 0
.L1_j:
    cmpq %r15, %r9
    jge .L1_j_done

    # index = i*nj + j
    movq %r8, %rsi
    imulq %r15, %rsi
    addq  %r9, %rsi
    movq (%rsp), %rdi       # E pointer
    movsd $0.0, (%rdi,%rsi,8)  # E[i][j] = 0

    xorq %rdx, %rdx         # k = 0
.L1_k:
    cmpq %r12, %rdx
    jge .L1_k_done

    # A[i*nk + k]
    movq %r8, %rcx
    imulq %r12, %rcx
    addq  %rdx, %rcx
    movq 8(%rsp), %rax      # A pointer
    movsd (%rax,%rcx,8), %xmm0

    # B[k*nj + j]
    movq %rdx, %rcx
    imulq %r15, %rcx
    addq  %r9, %rcx
    movsd (%r10,%rcx,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%rsi,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    incq %rdx
    jmp .L1_k
.L1_k_done:
    incq %r9
    jmp .L1_j
.L1_j_done:
    incq %r8
    jmp .L1_i
.L1_done:

    # ---- Compute F = C * D (nj x nl) ----
    # r11 holds F pointer, rbx holds C, rcx holds D (but rcx used for k)
    # Save D pointer on stack
    movq %rcx, 8(%rsp)      # save D pointer
    xorq %r8, %r8           # i = 0
.L2_i:
    cmpq %r15, %r8
    jge .L2_done
    xorq %r9, %r9           # j = 0
.L2_j:
    cmpq %r13, %r9
    jge .L2_j_done

    # index = i*nl + j
    movq %r8, %rsi
    imulq %r13, %rsi
    addq  %r9, %rsi
    movsd $0.0, (%r11,%rsi,8)  # F[i][j] = 0

    xorq %rdx, %rdx         # k = 0
.L2_k:
    cmpq %rbx, %rdx
    jge .L2_k_done

    # C[i*nm + k] - need nm from stack (was r8 originally, now saved?)
    # nm was in rdi originally, but we used rdi for E.  We need to reload.
    # Save nm on stack earlier?  Let's use stack slot 0 for E pointer, slot 8 for A pointer,
    # use another slot for nm.
    # Actually we didn't save nm.  Let's recover: nm is at r8 before we saved it?
    # Original r8 = nm.  We saved E in r8, but nm is lost.
    # We need to save nm earlier.  Let's fix by saving it at start.
    # We'll use subq $24, rsp and save nm at 16(%rsp)
    
    # From this point, we realize nm was lost.  We need to save it earlier.
    # Let's redo the start to save nm properly.

    # For now, continue with this bad version, but it will fail. We'll rewrite correctly.

    # Actually, let's start over with proper register allocation.
    # I'll write a clean version below.

    # Clean version:
    
    # Register usage:
    # r14 = ni, r15 = nj, r12 = nk, r13 = nl, rbx = nm
    # 8(%rsp) = E pointer, 16(%rsp) = A pointer, 24(%rsp) = B pointer
    # Save F, C, D, G pointers similarly.

    # I'll rewrite the function properly.

    # abort
    jmp .L_done_correct

.L_done_correct:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.text
.globl mm3
mm3_correct:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $64, %rsp          # room for saved pointers

    # Save loop counters
    movq %rdi, %r14         # ni
    movq %rsi, %r15         # nj
    movq %rdx, %r12         # nk
    movq %rcx, %r13         # nl
    movq %r8,  %rbx         # nm

    # Load pointers from stack
    movq 16(%rbp), %rax     # E
    movq %rax, 0(%rsp)
    movq 24(%rbp), %rax     # A
    movq %rax, 8(%rsp)
    movq 32(%rbp), %rax     # B
    movq %rax, 16(%rsp)
    movq 40(%rbp), %rax     # F
    movq %rax, 24(%rsp)
    movq 48(%rbp), %rax     # C
    movq %rax, 32(%rsp)
    movq 56(%rbp), %rax     # D
    movq %rax, 40(%rsp)
    movq 64(%rbp), %rax     # G
    movq %rax, 48(%rsp)

    # ---- Compute E = A * B ----
    xorq %r8, %r8           # i = 0
.L1a_i:
    cmpq %r14, %r8
    jge .L1a_done
    xorq %r9, %r9           # j = 0
.L1a_j:
    cmpq %r15, %r9
    jge .L1a_j_done

    movq %r8, %rsi
    imulq %r15, %rsi
    addq  %r9, %rsi
    movq 0(%rsp), %rdi      # E
    movsd $0.0, (%rdi,%rsi,8)

    xorq %rcx, %rcx         # k = 0
.L1a_k:
    cmpq %r12, %rcx
    jge .L1a_k_done

    movq %r8, %rdx
    imulq %r12, %rdx
    addq  %rcx, %rdx
    movq 8(%rsp), %rax      # A
    movsd (%rax,%rdx,8), %xmm0

    movq %rcx, %rdx
    imulq %r15, %rdx
    addq  %r9, %rdx
    movq 16(%rsp), %rax     # B
    movsd (%rax,%rdx,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%rsi,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    incq %rcx
    jmp .L1a_k
.L1a_k_done:
    incq %r9
    jmp .L1a_j
.L1a_j_done:
    incq %r8
    jmp .L1a_i
.L1a_done:

    # ---- Compute F = C * D ----
    xorq %r8, %r8           # i = 0
.L2a_i:
    cmpq %r15, %r8
    jge .L2a_done
    xorq %r9, %r9           # j = 0
.L2a_j:
    cmpq %r13, %r9
    jge .L2a_j_done

    movq %r8, %rsi
    imulq %r13, %rsi
    addq  %r9, %rsi
    movq 24(%rsp), %rdi     # F
    movsd $0.0, (%rdi,%rsi,8)

    xorq %rcx, %rcx         # k = 0
.L2a_k:
    cmpq %rbx, %rcx
    jge .L2a_k_done

    movq %r8, %rdx
    imulq %rbx, %rdx
    addq  %rcx, %rdx
    movq 32(%rsp), %rax     # C
    movsd (%rax,%rdx,8), %xmm0

    movq %rcx, %rdx
    imulq %r13, %rdx
    addq  %r9, %rdx
    movq 40(%rsp), %rax     # D
    movsd (%rax,%rdx,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%rsi,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    incq %rcx
    jmp .L2a_k
.L2a_k_done:
    incq %r9
    jmp .L2a_j
.L2a_j_done:
    incq %r8
    jmp .L2a_i
.L2a_done:

    # ---- Compute G = E * F ----
    xorq %r8, %r8           # i = 0
.L3a_i:
    cmpq %r14, %r8
    jge .L3a_done
    xorq %r9, %r9           # j = 0
.L3a_j:
    cmpq %r13, %r9
    jge .L3a_j_done

    movq %r8, %rsi
    imulq %r13, %rsi
    addq  %r9, %rsi
    movq 48(%rsp), %rdi     # G
    movsd $0.0, (%rdi,%rsi,8)

    xorq %rcx, %rcx         # k = 0
.L3a_k:
    cmpq %r15, %rcx
    jge .L3a_k_done

    movq %r8, %rdx
    imulq %r15, %rdx
    addq  %rcx, %rdx
    movq 0(%rsp), %rax      # E
    movsd (%rax,%rdx,8), %xmm0

    movq %rcx, %rdx
    imulq %r13, %rdx
    addq  %r9, %rdx
    movq 24(%rsp), %rax     # F
    movsd (%rax,%rdx,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%rsi,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    incq %rcx
    jmp .L3a_k
.L3a_k_done:
    incq %r9
    jmp .L3a_j
.L3a_j_done:
    incq %r8
    jmp .L3a_i
.L3a_done:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
