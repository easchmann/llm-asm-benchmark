# mm3 - G = (A*B) * (C*D)
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)

.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save sizes in callee-saved registers
    movq %rdi, %rbx      # ni
    movq %rsi, %r12      # nj
    movq %rdx, %r13      # nk
    movq %rcx, %r14      # nl
    movq %r8,  %r15      # nm

    # Save E pointer (was in r9)
    movq %r9, %rbp       # E

    # Load pointer arguments from stack
    # After 6 pushes, original RSP = current RSP + 48
    # 7th arg (A) at orig_rsp + 8  = rsp + 56
    # 8th arg (B) at orig_rsp + 16 = rsp + 64
    # 9th arg (F) at orig_rsp + 24 = rsp + 72
    # 10th arg (C) at orig_rsp + 32 = rsp + 80
    # 11th arg (D) at orig_rsp + 40 = rsp + 88
    # 12th arg (G) at orig_rsp + 48 = rsp + 96
    movq 56(%rsp), %r11   # A
    movq 64(%rsp), %r10   # B
    movq 72(%rsp), %r9    # F
    movq 80(%rsp), %r8    # C
    movq 88(%rsp), %rax   # D (volatile, will reload if needed)
    movq 96(%rsp), %rcx   # G

    # =========================================================================
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # =========================================================================
    xorl %esi, %esi              # i = 0
.L1_i:
    cmpq %rbx, %rsi
    jge .L1_done

    # Zero out E[i][0..nj-1]
    movq %rsi, %rax
    imulq %r12, %rax             # i * nj
    imulq $8, %rax               # i * nj * 8
    leaq (%rbp,%rax), %rax       # ptr = &E[i][0]
    xorl %edx, %edx              # j = 0
.L1_zero:
    cmpq %r12, %rdx
    jge .L1_zero_done
    movl $0, (%rax,%rdx,8)       # E[i][j] = 0
    incq %rdx
    jmp .L1_zero
.L1_zero_done:

    # p loop (p = 0..nk-1)
    xorl %edx, %edx              # p = 0
.L1_p:
    cmpq %r13, %rdx
    jge .L1_p_done

    # a = A[i][p]
    movq %rsi, %rax
    imulq %r13, %rax             # i * nk
    imulq $8, %rax
    leaq (%r11,%rax), %rax       # &A[i][0]
    movsd (%rax,%rdx,8), %xmm0

    # B row base: &B[p][0]
    movq %rdx, %rax
    imulq %r12, %rax             # p * nj
    imulq $8, %rax
    leaq (%r10,%rax), %rax       # &B[p][0]

    # E row base: &E[i][0]
    movq %rsi, %r11
    imulq %r12, %r11             # i * nj
    imulq $8, %r11
    leaq (%rbp,%r11), %r11       # &E[i][0]

    # j loop
    xorl %ecx, %ecx              # j = 0
.L1_j:
    cmpq %r12, %rcx
    jge .L1_j_done
    movsd (%rax,%rcx,8), %xmm1   # B[p][j]
    mulsd %xmm0, %xmm1
    movsd (%r11,%rcx,8), %xmm2   # E[i][j]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11,%rcx,8)
    incq %rcx
    jmp .L1_j
.L1_j_done:

    incq %edx                    # p++
    jmp .L1_p
.L1_p_done:
    incq %esi                    # i++
    jmp .L1_i
.L1_done:

    # =========================================================================
    # Step 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # =========================================================================
    xorl %esi, %esi              # i = 0
.L2_i:
    cmpq %r12, %rsi
    jge .L2_done

    # Zero F[i][0..nl-1]
    movq %rsi, %rax
    imulq %r14, %rax             # i * nl
    imulq $8, %rax
    leaq (%r9,%rax), %rax        # &F[i][0]
    xorl %edx, %edx              # j = 0
.L2_zero:
    cmpq %r14, %rdx
    jge .L2_zero_done
    movl $0, (%rax,%rdx,8)
    incq %rdx
    jmp .L2_zero
.L2_zero_done:

    # p loop (p = 0..nm-1)
    xorl %edx, %edx              # p = 0
.L2_p:
    cmpq %r15, %rdx
    jge .L2_p_done

    # a = C[i][p]
    movq %rsi, %rax
    imulq %r15, %rax             # i * nm
    imulq $8, %rax
    leaq (%r8,%rax), %rax        # &C[i][0]
    movsd (%rax,%rdx,8), %xmm0

    # D row base: &D[p][0]
    movq %rdx, %r11
    imulq %r14, %r11             # p * nl
    imulq $8, %r11
    leaq (%rax,%r11), %rax       # &D[p][0]

    # F row base: &F[i][0]
    movq %esi, %r11
    imulq %r14, %r11             # i * nl
    imulq $8, %r11
    leaq (%r9,%r11), %r11        # &F[i][0]

    # j loop
    xorl %ecx, %ecx              # j = 0
.L2_j:
    cmpq %r14, %rcx
    jge .L2_j_done
    movsd (%rax,%rcx,8), %xmm1   # D[p][j]
    mulsd %xmm0, %xmm1
    movsd (%r11,%rcx,8), %xmm2   # F[i][j]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11,%rcx,8)
    incq %rcx
    jmp .L2_j
.L2_j_done:

    incq %edx                    # p++
    jmp .L2_p
.L2_p_done:
    incq %esi                    # i++
    jmp .L2_i
.L2_done:

    # =========================================================================
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # =========================================================================
    xorl %esi, %esi              # i = 0
.L3_i:
    cmpq %rbx, %rsi
    jge .L3_done

    # Zero G[i][0..nl-1]
    movq %rsi, %rax
    imulq %r14, %rax             # i * nl
    imulq $8, %rax
    leaq (%rcx,%rax), %rax       # &G[i][0]
    xorl %edx, %edx              # j = 0
.L3_zero:
    cmpq %r14, %rdx
    jge .L3_zero_done
    movl $0, (%rax,%rdx,8)
    incq %rdx
    jmp .L3_zero
.L3_zero_done:

    # p loop (p = 0..nj-1)
    xorl %edx, %edx              # p = 0
.L3_p:
    cmpq %r12, %rdx
    jge .L3_p_done

    # a = E[i][p]
    movq %rsi, %rax
    imulq %r12, %rax             # i * nj
    imulq $8, %rax
    leaq (%rbp,%rax), %rax       # &E[i][0]
    movsd (%rax,%rdx,8), %xmm0

    # F row base: &F[p][0]
    movq %rdx, %r11
    imulq %r14, %r11             # p * nl
    imulq $8, %r11
    leaq (%r9,%r11), %rax        # &F[p][0]

    # G row base: &G[i][0]
    movq %esi, %r11
    imulq %r14, %r11             # i * nl
    imulq $8, %r11
    leaq (%rcx,%r11), %r11       # &G[i][0]

    # j loop
    xorl %ecx, %ecx              # j = 0
.L3_j:
    cmpq %r14, %rcx
    jge .L3_j_done
    movsd (%rax,%rcx,8), %xmm1   # F[p][j]
    mulsd %xmm0, %xmm1
    movsd (%r11,%rcx,8), %xmm2   # G[i][j]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11,%rcx,8)
    incq %rcx
    jmp .L3_j
.L3_j_done:

    incq %edx                    # p++
    jmp .L3_p
.L3_p_done:
    incq %esi                    # i++
    jmp .L3_i
.L3_done:

    # =========================================================================
    # Epilogue
    # =========================================================================
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm3, .-mm3
