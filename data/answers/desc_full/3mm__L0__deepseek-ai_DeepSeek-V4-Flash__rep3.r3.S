.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save integer sizes in callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %rbx          # nl
    movq %r8, %r15           # nm

    # Load pointers from stack arguments
    # Stack arguments start at offset 16(%rbp) after return address (8) + saved rbp (8)
    movq 16(%rbp), %r8       # E
    movq 24(%rbp), %r9       # A
    movq 32(%rbp), %r10      # B
    movq 40(%rbp), %r11      # F
    movq 48(%rbp), %r12      # C
    movq 56(%rbp), %r13      # D
    movq 64(%rbp), %r14      # G

    # We re-purpose %r12-%r14 for pointers, but they were saved before; we'll restore later.

    # We need to save the pointers in callee-saved registers that we'll keep.
    # Let's use %r8-%r11 for pointers and keep sizes in stack or original callee-saved.
    # But we already overwrote %r12-%r14, so we need to save them again temporarily.
    # Instead, let's keep sizes in %r12-%r15 and pointers in %r8-%r11, and we'll
    # store the original sizes in locals on the stack.

    # Actually, it's cleaner to just keep sizes in memory on stack and use registers freely.
    # Let's allocate 64 bytes for local storage of sizes and pointers.

    subq $64, %rsp

    # Store sizes
    movq %rdi, 0(%rsp)       # ni
    movq %rsi, 8(%rsp)       # nj
    movq %rdx, 16(%rsp)      # nk
    movq %rcx, 24(%rsp)      # nl
    movq %r8, 32(%rsp)       # nm

    # Store pointers from stack args
    movq 16(%rbp), %rax
    movq %rax, 40(%rsp)      # E
    movq 24(%rbp), %rax
    movq %rax, 48(%rsp)      # A
    movq 32(%rbp), %rax
    movq %rax, 56(%rsp)      # B
    movq 40(%rbp), %rax
    movq %rax, 64(%rsp)      # F
    movq 48(%rbp), %rax
    movq %rax, 72(%rsp)      # C
    movq 56(%rbp), %rax
    movq %rax, 80(%rsp)      # D
    movq 64(%rbp), %rax
    movq %rax, 88(%rsp)      # G

    # ---- First product: E = A * B  (ni x nj) ----
    movq 0(%rsp), %r12       # ni
    movq 8(%rsp), %r13       # nj
    movq 16(%rsp), %r14      # nk

    xorq %r8, %r8            # i = 0
.L_first_i:
    cmpq %r12, %r8
    jge .L_first_done
    xorq %r9, %r9            # j = 0
.L_first_j:
    cmpq %r13, %r9
    jge .L_first_next_i

    # E[i*nj + j] = 0
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq 40(%rsp), %rdi      # E
    leaq (%rdi,%rax,8), %r10

    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10)

    # Compute dot product
    xorq %rcx, %rcx          # k = 0
    pxor %xmm1, %xmm1

    # A + i*nk
    movq 48(%rsp), %r11
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%r11,%rax,8), %rsi

    # B + j
    movq 56(%rsp), %rdx
    addq %r9, %rdx

.L_first_k:
    cmpq %r14, %rcx
    jge .L_first_k_done

    movsd (%rsi,%rcx,8), %xmm2
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%rdx,%rax,8), %rdi
    movsd (%rdi), %xmm3

    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %rcx
    jmp .L_first_k

.L_first_k_done:
    movsd %xmm1, (%r10)
    incq %r9
    jmp .L_first_j

.L_first_next_i:
    incq %r8
    jmp .L_first_i
.L_first_done:

    # ---- Second product: F = C * D  (nj x nl) ----
    movq 8(%rsp), %r12       # nj
    movq 24(%rsp), %r13      # nl
    movq 32(%rsp), %r14      # nm

    xorq %r8, %r8            # i = 0
.L_second_i:
    cmpq %r12, %r8
    jge .L_second_done
    xorq %r9, %r9            # j = 0
.L_second_j:
    cmpq %r13, %r9
    jge .L_second_next_i

    # F[i*nl + j] = 0
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq 64(%rsp), %rdi      # F
    leaq (%rdi,%rax,8), %r10

    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10)

    # Compute dot product
    xorq %rcx, %rcx          # k = 0
    pxor %xmm1, %xmm1

    # C + i*nm
    movq 72(%rsp), %r11
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%r11,%rax,8), %rsi

    # D + j
    movq 80(%rsp), %rdx
    addq %r9, %rdx

.L_second_k:
    cmpq %r14, %rcx
    jge .L_second_k_done

    movsd (%rsi,%rcx,8), %xmm2
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%rdx,%rax,8), %rdi
    movsd (%rdi), %xmm3

    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %rcx
    jmp .L_second_k

.L_second_k_done:
    movsd %xmm1, (%r10)
    incq %r9
    jmp .L_second_j

.L_second_next_i:
    incq %r8
    jmp .L_second_i
.L_second_done:

    # ---- Third product: G = E * F  (ni x nl) ----
    movq 0(%rsp), %r12       # ni
    movq 24(%rsp), %r13      # nl
    movq 8(%rsp), %r14       # nj (for k loop)

    xorq %r8, %r8            # i = 0
.L_third_i:
    cmpq %r12, %r8
    jge .L_third_done
    xorq %r9, %r9            # j = 0
.L_third_j:
    cmpq %r13, %r9
    jge .L_third_next_i

    # G[i*nl + j] = 0
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    movq 88(%rsp), %rdi      # G
    leaq (%rdi,%rax,8), %r10

    pxor %xmm0, %xmm0
    movsd %xmm0, (%r10)

    # Compute dot product
    xorq %rcx, %rcx          # k = 0
    pxor %xmm1, %xmm1

    # E + i*nj
    movq 40(%rsp), %r11
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%r11,%rax,8), %rsi

    # F + j
    movq 64(%rsp), %rdx
    addq %r9, %rdx

.L_third_k:
    cmpq %r14, %rcx
    jge .L_third_k_done

    movsd (%rsi,%rcx,8), %xmm2
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%rdx,%rax,8), %rdi
    movsd (%rdi), %xmm3

    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %rcx
    jmp .L_third_k

.L_third_k_done:
    movsd %xmm1, (%r10)
    incq %r9
    jmp .L_third_j

.L_third_next_i:
    incq %r8
    jmp .L_third_i
.L_third_done:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
