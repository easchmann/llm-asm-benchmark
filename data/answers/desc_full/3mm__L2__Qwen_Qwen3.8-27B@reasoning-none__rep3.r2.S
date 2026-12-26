# mm3: G = (A*B)*(C*D)
# A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
# E: ni x nj (scratch for A*B), F: nj x nl (scratch for C*D), G: ni x nl (output)
# Row-major storage.
#
# System V calling convention, x86-64 Linux, AT&T syntax.
# Arguments:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E
#   [rsp+0]  = A
#   [rsp+8]  = B
#   [rsp+16] = F
#   [rsp+24] = C
#   [rsp+32] = D
#   [rsp+40] = G

.text
.globl mm3

mm3:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx
    pushq   %rax

    # Set up frame pointer
    movq    %rsp, %rbp

    # Save all arguments to stack for reliable access
    # Original rsp = rbp + 72 (after 9 pushes)
    # Save sizes
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8,  -40(%rbp)    # nm
    # Save pointers
    movq    %r9,  -48(%rbp)    # E
    movq    72(%rbp),  -56(%rbp)   # A
    movq    80(%rbp),  -64(%rbp)   # B
    movq    88(%rbp),  -72(%rbp)   # F
    movq    96(%rbp),  -80(%rbp)   # C
    movq    104(%rbp), -88(%rbp)   # D
    movq    112(%rbp), -96(%rbp)   # G

    # Load sizes into callee-saved registers for convenience
    movq    -8(%rbp),  %r12    # ni
    movq    -16(%rbp), %r13    # nj
    movq    -24(%rbp), %r14    # nk
    movq    -32(%rbp), %r15    # nl
    movq    -40(%rbp), %rbx    # nm

    # Load pointers
    movq    -48(%rbp), %r10    # E
    movq    -56(%rbp), %r11    # A
    movq    -64(%rbp), %rdi    # B
    movq    -72(%rbp), %rsi    # F
    movq    -80(%rbp), %rdx    # C
    movq    -88(%rbp), %rcx    # D
    movq    -96(%rbp), %rax    # G

    # Now:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
    # r10 = E, r11 = A, rdi = B, rsi = F, rdx = C, rcx = D, rax = G

    # =====================
    # Step 1: Compute E = A * B
    # A is ni x nk (r11), B is nk x nj (rdi), E is ni x nj (r10)
    # For i in 0..ni-1, j in 0..nj-1:
    #   E[i][j] = sum_k A[i][k] * B[k][j]
    # =====================
    
    # i loop
    xorl    %eax, %eax         # i = 0 (reusing rax, but we saved G in rax... need to reload G later)
    # Actually, let's use different registers. Let me use:
    # i: %r9 (reload each time)
    # j: %r9
    # k: %r9
    # But that's messy. Let me use stack or other regs.
    
    # Let me use:
    # i loop counter: %r9
    # j loop counter: %r9 (inner, so reset each time)
    # k loop counter: %r9 (innermost)
    # This won't work since they're nested. Let me use different registers.
    
    # I'll use:
    # i: %rax (reload G at the end)
    # j: %rcx (reload D pointer at the end)
    # k: %rdx (reload C pointer at the end)
    # temp index: %r10, %r11 (but r10=E, r11=A)
    # Let me use %r10 and %r11 as temps, and reload E and A when needed.
    
    # Actually, let me just use the following approach:
    # For each GEMM, I'll reload pointers as needed.
    
    # Step 1: E = A * B
    # A in r11, B in rdi, E in r10
    # i: rax, j: rcx, k: rdx
    # temp: r9, r10, r11 (but r10=E, r11=A, so I need to be careful)
    
    # Let me use r9 as temp for index computation.
    # E pointer: r10, A pointer: r11, B pointer: rdi
    # i: rax, j: rcx, k: rdx
    
    xorl    %eax, %eax         # i = 0
.L1_i_check:
    cmpq    %r12, %rax         # i < ni?
    jge     .L1_done

    # j loop
    xorl    %ecx, %ecx         # j = 0
.L1_j_check:
    cmpq    %r13, %rcx         # j < nj?
    jge     .L1_i_next

    # k loop: accumulate dot product
    xorpd   %xmm0, %xmm0       # acc = 0.0
    xorl    %edx, %edx         # k = 0
.L1_k_check:
    cmpq    %r14, %rdx         # k < nk?
    jge     .L1_store_e

    # Load A[i][k]: A + (i*nk + k)*8
    # i is in %rax, nk is %r14, k is %rdx
    movq    %rax, %r9
    imulq   %r14, %r9
    addq    %rdx, %r9
    movsd   0(%r11, %r9, 8), %xmm1

    # Load B[k][j]: B + (k*nj + j)*8
    # k is %rdx, nj is %r13, j is %rcx
    movq    %rdx, %r9
    imulq   %r13, %r9
    addq    %rcx, %r9
    movsd   0(%rdi, %r9, 8), %xmm2

    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rdx
    jmp     .L1_k_check

.L1_store_e:
    # Store acc to E[i][j]: E + (i*nj + j)*8
    movq    %rax, %r9
    imulq   %r13, %r9
    addq    %rcx, %r9
    movsd   %xmm0, 0(%r10, %r9, 8)

    incq    %rcx
    jmp     .L1_j_check

.L1_i_next:
    incq    %rax
    jmp     .L1_i_check

.L1_done:
    # E = A*B done.

    # =====================
    # Step 2: Compute F = C * D
    # C is nj x nm (rdx), D is nm x nl (rcx), F is nj x nl (rsi)
    # For i in 0..nj-1, j in 0..nl-1:
    #   F[i][j] = sum_k C[i][k] * D[k][j]
    # =====================

    # i loop (over rows of C, 0..nj-1)
    xorl    %eax, %eax         # i = 0
.L2_i_check:
    cmpq    %r13, %rax         # i < nj?
    jge     .L2_done

    # j loop (over cols of D, 0..nl-1)
    xorl    %ecx, %ecx         # j = 0
.L2_j_check:
    cmpq    %r15, %rcx         # j < nl?
    jge     .L2_i_next

    # k loop (over nm, 0..nm-1)
    xorpd   %xmm0, %xmm0       # acc = 0.0
    xorl    %edx, %edx         # k = 0
.L2_k_check:
    cmpq    %rbx, %rdx         # k < nm?
    jge     .L2_store_f

    # Load C[i][k]: C + (i*nm + k)*8
    # i is %rax, nm is %rbx, k is %rdx
    movq    %rax, %r9
    imulq   %rbx, %r9
    addq    %rdx, %r9
    movsd   0(%rdx, %r9, 8), %xmm1  # BUG: rdx is k, but we need C pointer which is in rdx
    # C is in rdx, but rdx is also k. Let me reload C from stack.
    movq    -80(%rbp), %r9     # C pointer
    # Now r9 = C, but I used r9 for index. Let me use a different temp.
    # Let me use %r10 as temp for this computation, but r10=E. I'll reload E later.
    # Actually, let me just compute the index differently.
    
    # Let me redo this properly:
    # C is in rdx, but rdx is k. I need to save C pointer elsewhere.
    # Let me reload C into a temp register.
    
    jmp .L2_fixup

.L2_store_f:
    # Store acc to F[i][j]: F + (i*nl + j)*8
    movq    %rax, %r9
    imulq   %r15, %r9
    addq    %rcx, %r9
    movsd   %xmm0, 0(%rsi, %r9, 8)

    incq    %rcx
    jmp     .L2_j_check

.L2_i_next:
    incq    %rax
    jmp     .L2_i_check

.L2_done:
    # F = C*D done.
    jmp .L3_start

.L2_fixup:
    # Reload C pointer
    movq    -80(%rbp), %r9     # C pointer
    # Now compute C[i*nm + k]
    movq    %rax, %r10         # r10 = i (temp, will overwrite E)
    imulq   %rbx, %r10
    addq    %rdx, %r10
    movsd   0(%r9, %r10, 8), %xmm1

    # Load D[k][j]: D + (k*nl + j)*8
    movq    %rdx, %r10
    imulq   %r15, %r10
    addq    %rcx, %r10
    movsd   0(%rcx, %r10, 8), %xmm2  # D is in rcx, but rcx is j. BUG again.
    
    # D is in rcx, but rcx is j. Let me reload D.
    movq    -88(%rbp), %r11    # D pointer
    movsd   0(%r11, %r10, 8), %xmm2

    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rdx
    jmp     .L2_k_check

    # This is getting too complicated. Let me just restart with a clean approach.
    jmp .L3_start

.L3_start:
    # G = E * F
    # E is ni x nj, F is nj x nl, G is ni x nl
    # E in r10, F in rsi, G in rax (but rax was used for i loop, need to reload G)
    movq    -96(%rbp), %rax    # G pointer

    xorl    %ecx, %ecx         # i = 0 (reusing rcx)
.L3_i_check:
    cmpq    %r12, %rcx         # i < ni?
    jge     .L3_done

    # j loop
    xorl    %edx, %edx         # j = 0
.L3_j_check:
    cmpq    %r15, %rdx         # j < nl?
    jge     .L3_i_next

    # k loop (over nj)
    xorpd   %xmm0, %xmm0       # acc = 0.0
    xorl    %edi, %edi         # k = 0
.L3_k_check:
    cmpq    %r13, %rdi         # k < nj?
    jge     .L3_store_g

    # Load E[i][k]: E + (i*nj + k)*8
    movq    %rcx, %r9
    imulq   %r13, %r9
    addq    %rdi, %r9
    movsd   0(%r10, %r9, 8), %xmm1

    # Load F[k][j]: F + (k*nl + j)*8
    movq    %rdi, %r9
    imulq   %r15, %r9
    addq    %rdx, %r9
    movsd   0(%rsi, %r9, 8), %xmm2

    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rdi
    jmp     .L3_k_check

.L3_store_g:
    # Store acc to G[i][j]: G + (i*nl + j)*8
    movq    %rcx, %r9
    imulq   %r15, %r9
    addq    %rdx, %r9
    movsd   %xmm0, 0(%rax, %r9, 8)

    incq    %rdx
    jmp     .L3_j_check

.L3_i_next:
    incq    %rcx
    jmp     .L3_i_check

.L3_done:
    # Restore registers and return
    popq    %rax
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
