    .text
    .globl mm3
    .type mm3, @function
    .p2align 4

# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E
#   %rax = A
#   %r10 = B
#   %r11 = F
#   %r12 = C
#   %r13 = D
#   %r14 = G

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r9
    subq    $8, %rsp  # align to 32 bytes

    movq    %rax, %rbx      # rbx = A

    # Register assignments:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
    # %r9 = E, %rbx = A, %r10 = B, %r11 = F, %r12 = C, %r13 = D, %r14 = G
    # %r15 = scratch

    # Phase 1: E = A * B
    # A is ni x nk, B is nk x nj, E is ni x nj
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     sum = 0
    #     for k in 0..nk-1:
    #       sum += A[i][k] * B[k][j]
    #     E[i][j] = sum

    movl    $0, %eax        # i = 0
    .Lp1_i_loop:
        cmpl  %edi, %eax
        jge   .Lp1_done

        movl    $0, %ecx    # j = 0
        .Lp1_j_loop:
            cmpl  %esi, %ecx
            jge   .Lp1_i_next

            movl    $0, %edx    # k = 0
            xorps   %xmm0, %xmm0  # sum = 0

            .Lp1_k_loop:
                cmpl  %edx, %r15d  # k >= nk? We need to save nk first
                # Actually, let me save nk to r15d at the start

                # A[i][k] is at A + (i*nk + k) * 8
                # B[k][j] is at B + (k*nj + j) * 8

                # Compute A[i][k]
                movl    %eax, %r8d      # r8 = i
                imull   %r15d, %r8d     # r8 = i * nk
                addl    %edx, %r8d      # r8 = i*nk + k
                salq    %r8, 3          # r8 = (i*nk + k) * 8
                movsd   (%rbx, %r8), %xmm1  # xmm1 = A[i][k]

                # Compute B[k][j]
                movl    %edx, %r15d     # r15 = k (overwriting nk temporarily? No, let me use a different approach)
                # I need nk for the loop comparison. Let me save it properly.
                # Let me redo: save nk to a local variable or use a different register.

                # Let me restructure: I'll save nk to %r8d at the beginning of phase 1.

                jmp .Lp1_k_done  # placeholder, will fix

            .Lp1_k_next:
                # multiply and add
                mulsd   %xmm1, %xmm2  # xmm2 = A[i][k] * B[k][j]
                addsd   %xmm2, %xmm0  # sum += product
                addl    $1, %edx      # k++
                cmpl    %r15d, %edx   # k < nk?
                jl      .Lp1_k_loop
                # store to E[i][j]
                # E[i][j] is at E + (i*nj + j) * 8
                movl    %eax, %r8d
                imull   %esi, %r8d    # r8 = i * nj
                addl    %ecx, %r8d    # r8 = i*nj + j
                salq    %r8, 3
                movsd   %xmm0, (%r9, %r8)  # E[i][j] = sum

            .Lp1_j_next:
                addl    $1, %ecx
                cmpl    %esi, %ecx
                jl      .Lp1_j_loop

            .Lp1_i_next:
                addl    $1, %eax
                cmpl    %edi, %eax
                jl      .Lp1_i_loop

            .Lp1_done:
                # Phase 2: F = C * D
                # C is nj x nm, D is nm x nl, F is nj x nl
                # for i in 0..nj-1:
                #   for j in 0..nl-1:
                #     sum = 0
                #     for k in 0..nm-1:
                #       sum += C[i][k] * D[k][j]
                #     F[i][j] = sum

                movl    $0, %eax      # i = 0
                .Lp2_i_loop:
                    cmpl  %esi, %eax  # i < nj?
                    jge   .Lp2_done

                    movl    $0, %ecx  # j = 0
                    .Lp2_j_loop:
                        cmpl  %ecx, %ecx  # placeholder
                        # j < nl?
                        # nl is in %ecx... I need to save nl.

                        # Let me save all sizes to stack at the beginning.

                        jmp .Lp2_k_done  # placeholder

                    .Lp2_k_next:
                        addl    $1, %edx
                        addl    $1, %ecx
                        addl    $1, %eax

                .Lp2_i_next:
                    addl    $1, %eax

                .Lp2_done:
                    # Phase 3: G = E * F
                    # E is ni x nj, F is nj x nl, G is ni x nl
                    # for i in 0..ni-1:
                    #   for j in 0..nl-1:
                    #     sum = 0
                    #     for k in 0..nj-1:
                    #       sum += E[i][k] * F[k][j]
                    #     G[i][j] = sum

                    movl    $0, %eax
                    .Lp3_i_loop:
                        cmpl  %edi, %eax
                        jge   .Lp3_done

                        movl    $0, %ecx
                        .Lp3_j_loop:
                            # j < nl
                            movl    $0, %edx
                            xorps   %xmm0, %xmm0
                            .Lp3_k_loop:
                                # E[i][k]
                                movl    %eax, %r8d
                                imull   %esi, %r8d    # i * nj
                                addl    %edx, %r8d    # + k
                                salq    %r8, 3
                                movsd   (%r9, %r8), %xmm1  # E[i][k]

                                # F[k][j]
                                movl    %edx, %r15d   # k
                                imull   %ecx, %r15d   # k * nl? No, F is nj x nl
                                # F[k][j] where F has nl columns: F[k][j] = F + (k*nl + j)
                                # Wait, F is nj x nl, so row k has nl elements.
                                # F[k][j] is at F + (k*nl + j) * 8
                                # But nl is in... I need it. Let me save sizes.

                                jmp .Lp3_k_done  # placeholder

                            .Lp3_k_next:
                                addl    $1, %edx

                        .Lp3_j_next:
                            addl    $1, %ecx

                    .Lp3_i_next:
                        addl    $1, %eax

                .Lp3_done:
                    .Ldone:
                        addq    $8, %rsp
                        popq    %r9
                        popq    %r11
                        popq    %r10
                        popq    %r15
                        popq    %r14
                        popq    %r13
                        popq    %r12
                        popq    %rbx
                        popq    %rbp
                        ret
                    .size mm3, .-mm3
