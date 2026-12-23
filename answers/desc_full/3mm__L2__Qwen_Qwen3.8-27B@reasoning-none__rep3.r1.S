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
    movq    -64(%rbp), %r12    # B  (overwrites ni, but ni is in r12... wait)
    # Actually let me use different register allocation:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm (sizes)
    # For pointers, I'll use rdi, rsi, rdx, rcx, r8, r9 as temporaries,
    # but I need to be careful not to clobber sizes.
    
    # Let me reload pointers into dedicated registers:
    # I'll use r8, r9, rdi, rsi, rdx, rcx as temporary pointer registers
    # and keep sizes in r12-r15, rbx.
    
    movq    -48(%rbp), %r8     # E
    movq    -56(%rbp), %r9     # A
    movq    -64(%rbp), %rdi    # B
    movq    -72(%rbp), %rsi    # F
    movq    -80(%rbp), %rdx    # C
    movq    -88(%rbp), %rcx    # D
    movq    -96(%rbp), %r10    # G

    # Now:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
    # r8 = E, r9 = A, rdi = B, rsi = F, rdx = C, rcx = D, r10 = G

    # =====================
    # Step 1: Compute E = A * B
    # A is ni x nk (r9), B is nk x nj (rdi), E is ni x nj (r8)
    # For i in 0..ni-1, j in 0..nj-1:
    #   E[i][j] = sum_k A[i][k] * B[k][j]
    # =====================
    
    # i loop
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
    movq    %rax, %r11
    imulq   %r14, %r11
    addq    %rdx, %r11
    movsd   0(%r9, %r11, 8), %xmm1

    # Load B[k][j]: B + (k*nj + j)*8
    # k is %rdx, nj is %r13, j is %rcx
    movq    %rdx, %r11
    imulq   %r13, %r11
    addq    %rcx, %r11
    movsd   0(%rdi, %r11, 8), %xmm2

    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rdx
    jmp     .L1_k_check

.L1_store_e:
    # Store acc to E[i][j]: E + (i*nj + j)*8
    movq    %rax, %r11
    imulq   %r13, %r11
    addq    %rcx, %r11
    movsd   %xmm0, 0(%r8, %r11, 8)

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
    movq    %rax, %r11
    imulq   %rbx, %r11
    addq    %rdx, %r11
    movsd   0(%rdx, %r11, 8), %xmm1  # BUG: rdx is k, but we need C pointer which is in... 
    # Wait, C is in %rdx? No, I loaded C into %rdx earlier. But %rdx is being used as k index!
    # I made an error in register allocation. Let me fix this.
    # C was loaded into %rdx, but I'm using %rdx for k loop.
    # I need to reload C pointer or use a different register.
    # Let me reload C from stack.
    
    # Actually, let me just reload all pointers fresh since I'm in a mess.
    movq    -80(%rbp), %r11    # C pointer
    movsd   0(%r11, %r11, 8), %xmm1  # Still wrong, r11 is both base and index
    # This is getting too complex. Let me restart with proper register allocation.
    
    jmp .L2_redo

.L2_store_f:
    # This won't be reached
    jmp .L2_redo

.L2_i_next:
    jmp .L2_redo

.L2_done:
    jmp .L2_redo

.L2_redo:
    # Proper register allocation for all three GEMM operations.
    # Sizes: r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
    # I'll use the following scheme for each GEMM:
    #   Base matrix 1 pointer: r8
    #   Base matrix 2 pointer: r9
    #   Output matrix pointer: r10
    #   i index: rax
    #   j index: rcx
    #   k index: rdx
    #   temp: r11

    # Reload pointers
    movq    -56(%rbp), %r8     # A
    movq    -64(%rbp), %r9     # B
    movq    -48(%rbp), %r10    # E

    # E = A * B
    xorl    %eax, %eax         # i = 0
.Lg1_i:
    cmpq    %r12, %rax         # i < ni?
    jge     .Lg1_done
    xorl    %ecx, %ecx         # j = 0
.Lg1_j:
    cmpq    %r13, %rcx         # j < nj?
    jge     .Lg1_in
    xorpd   %xmm0, %xmm0       # acc = 0
    xorl    %edx, %edx         # k = 0
.Lg1_k:
    cmpq    %r14, %rdx         # k < nk?
    jge     .Lg1_se
    # A[i*nk + k]
    movq    %rax, %r11
    imulq   %r14, %r11
    addq    %rdx, %r11
    movsd   0(%r8, %r11, 8), %xmm1
    # B[k*nj + j]
    movq    %rdx, %r11
    imulq   %r13, %r11
    addq    %rcx, %r11
    movsd   0(%r9, %r11, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    jmp     .Lg1_k
.Lg1_se:
    # E[i*nj + j]
    movq    %rax, %r11
    imulq   %r13, %r11
    addq    %rcx, %r11
    movsd   %xmm0, 0(%r10, %r11, 8)
    incq    %rcx
    jmp     .Lg1_j
.Lg1_in:
    incq    %rax
    jmp     .Lg1_i
.Lg1_done:

    # F = C * D
    # C is nj x nm, D is nm x nl, F is nj x nl
    movq    -80(%rbp), %r8     # C
    movq    -88(%rbp), %r9     # D
    movq    -72(%rbp), %r10    # F

    xorl    %eax, %eax         # i = 0 (row in C)
.Lg2_i:
    cmpq    %r13, %rax         # i < nj?
    jge     .Lg2_done
    xorl    %ecx, %ecx         # j = 0 (col in D)
.Lg2_j:
    cmpq    %r15, %rcx         # j < nl?
    jge     .Lg2_in
    xorpd   %xmm0, %xmm0       # acc = 0
    xorl    %edx, %edx         # k = 0
.Lg2_k:
    cmpq    %rbx, %rdx         # k < nm?
    jge     .Lg2_sf
    # C[i*nm + k]
    movq    %rax, %r11
    imulq   %rbx, %r11
    addq    %rdx, %r11
    movsd   0(%r8, %r11, 8), %xmm1
    # D[k*nl + j]
    movq    %rdx, %r11
    imulq   %r15, %r11
    addq    %rcx, %r11
    movsd   0(%r9, %r11, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    jmp     .Lg2_k
.Lg2_sf:
    # F[i*nl + j]
    movq    %rax, %r11
    imulq   %r15, %r11
    addq    %rcx, %r11
    movsd   %xmm0, 0(%r10, %r11, 8)
    incq    %rcx
    jmp     .Lg2_j
.Lg2_in:
    incq    %rax
    jmp     .Lg2_i
.Lg2_done:

    # G = E * F
    # E is ni x nj, F is nj x nl, G is ni x nl
    movq    -48(%rbp), %r8     # E
    movq    -72(%rbp), %r9     # F
    movq    -96(%rbp), %r10    # G

    xorl    %eax, %eax         # i = 0 (row in E)
.Lg3_i:
    cmpq    %r12, %rax         # i < ni?
    jge     .Lg3_done
    xorl    %ecx, %ecx         # j = 0 (col in F)
.Lg3_j:
    cmpq    %r15, %rcx         # j < nl?
    jge     .Lg3_in
    xorpd   %xmm0, %xmm0       # acc = 0
    xorl    %edx, %edx         # k = 0
.Lg3_k:
    cmpq    %r13, %rdx         # k < nj?
    jge     .Lg3_sg
    # E[i*nj + k]
    movq    %rax, %r11
    imulq   %r13, %r11
    addq    %rdx, %r11
    movsd   0(%r8, %r11, 8), %xmm1
    # F[k*nl + j]
    movq    %rdx, %r11
    imulq   %r15, %r11
    addq    %rcx, %r11
    movsd   0(%r9, %r11, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    jmp     .Lg3_k
.Lg3_sg:
    # G[i*nl + j]
    movq    %rax, %r11
    imulq   %r15, %r11
    addq    %rcx, %r11
    movsd   %xmm0, 0(%r10, %r11, 8)
    incq    %rcx
    jmp     .Lg3_j
.Lg3_in:
    incq    %rax
    jmp     .Lg3_i
.Lg3_done:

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

    # Unused labels
.L1_i_check_unused:
.L1_j_check_unused:
.L1_k_check_unused:
.L1_store_e_unused:
.L1_i_next_unused:
.L1_done_unused:
.L2_i_check_unused:
.L2_j_check_unused:
.L2_k_check_unused:
.L2_store_f_unused:
.L2_i_next_unused:
.L2_done_unused:
    ret
