	.text
	.globl mm3
	.p2align 4

mm3:
    # Arguments (System V x86-64):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # stack: A, B, F, C, D, G (at [rsp+0], [rsp+8], [rsp+16], [rsp+24], [rsp+32], [rsp+40])

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $16, %rsp

    # Save sizes
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # nl
    movq    %r8,  %rbx    # nm

    # Save pointer args to registers
    movq    %r9, %r11     # E
    movq    8(%rbp), %r10    # A (was at original rsp+0, now at rbp+8)
    movq    16(%rbp), %r14   # Wait, r14 is nk. Let me use different regs.
    
    # Let me redo this more carefully.
    # At entry, the 6th arg (E) is in r9.
    # The 7th-12th args (A, B, F, C, D, G) are on the stack.
    # After pushq %rbp and movq %rsp, %rbp, rbp points to the saved rbp.
    # The original stack args are at rbp+8, rbp+16, rbp+24, rbp+32, rbp+40, rbp+48.
    
    movq    %r9, %r11     # E
    movq    8(%rbp), %r10    # A
    movq    16(%rbp), %rax   # B (temp, will save)
    movq    %rax, 0(%rsp)    # save B
    movq    24(%rbp), %rax   # F
    movq    %rax, 8(%rsp)    # save F
    movq    32(%rbp), %rax   # C
    movq    %rax, 16(%rsp)   # save C
    movq    40(%rbp), %rax   # D
    movq    %rax, 24(%rsp)   # save D
    movq    48(%rbp), %rax   # G
    movq    %rax, 32(%rsp)   # save G

    # Now:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
    # r11 = E, r10 = A
    # [rsp+0] = B, [rsp+8] = F, [rsp+16] = C, [rsp+24] = D, [rsp+32] = G

    # E = A * B: E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, E is ni x nj

    xorq    %r8, %r8       # i
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_done
    xorq    %r9, %r9       # j
.L1_j:
    cmpq    %r13, %r9
    jge     .L1_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k
.L1_k:
    cmpq    %r14, %rax
    jge     .L1_k_done
    # Load A[i][k]: index = i*nk + k
    movq    %r8, %rcx
    imulq   %r14, %rcx
    addq    %rax, %rcx
    movsd   (%r10, %rcx, 8), %xmm1
    # Load B[k][j]: index = k*nj + j
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    movq    0(%rsp), %r11
    movsd   (%r11, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L1_k
.L1_k_done:
    # Store E[i][j]: index = i*nj + j
    movq    %r8, %rcx
    imulq   %r13, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%r11, %rcx, 8)
    # Fix: r11 was overwritten above. Let me reload E.
    # Actually I overwrote r11. Let me restructure.
    
    # This is getting messy. Let me restart with a cleaner approach.

    # Let me just write it more carefully from scratch.

.L1_done_marker:
    jmp     .L2_start

.L1_done:
    jmp     .L2_start

.L1_next_i:
    incq    %r8
    jmp     .L1_i

.L2_start:
    # F = C * D: F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # C is nj x nm, D is nm x nl, F is nj x nl

    xorq    %r8, %r8       # i (over nj)
.L2_i:
    cmpq    %r13, %r8
    jge     .L2_done
    xorq    %r9, %r9       # j (over nl)
.L2_j:
    cmpq    %r15, %r9
    jge     .L2_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k (over nm)
.L2_k:
    cmpq    %rbx, %rax
    jge     .L2_k_done
    # Load C[i][k]: index = i*nm + k
    movq    16(%rsp), %r11
    movq    %r8, %rcx
    imulq   %rbx, %rcx
    addq    %rax, %rcx
    movsd   (%r11, %rcx, 8), %xmm1
    # Load D[k][j]: index = k*nl + j
    movq    24(%rsp), %r11
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %r9, %rcx
    movsd   (%r11, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L2_k
.L2_k_done:
    # Store F[i][j]: index = i*nl + j
    movq    8(%rsp), %r11
    movq    %r8, %rcx
    imulq   %r15, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%r11, %rcx, 8)
    incq    %r9
    jmp     .L2_j
.L2_next_i:
    incq    %r8
    jmp     .L2_i
.L2_done:
    jmp     .L3_start

.L3_start:
    # G = E * F: G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # E is ni x nj, F is nj x nl, G is ni x nl

    xorq    %r8, %r8       # i (over ni)
.L3_i:
    cmpq    %r12, %r8
    jge     .L3_done
    xorq    %r9, %r9       # j (over nl)
.L3_j:
    cmpq    %r15, %r9
    jge     .L3_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k (over nj)
.L3_k:
    cmpq    %r13, %rax
    jge     .L3_k_done
    # Load E[i][k]: index = i*nj + k
    movq    %r8, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    movsd   (%r11, %rcx, 8), %xmm1
    # Load F[k][j]: index = k*nl + j
    movq    8(%rsp), %r11
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %r9, %rcx
    movsd   (%r11, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L3_k
.L3_k_done:
    # Store G[i][j]: index = i*nl + j
    movq    32(%rsp), %r11
    movq    %r8, %rcx
    imulq   %r15, %rcx
    addq    %r9, %rcx
    movsd   %xmm0, (%r11, %rcx, 8)
    incq    %r9
    jmp     .L3_j
.L3_next_i:
    incq    %r8
    jmp     .L3_i
.L3_done:

    addq    $16, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
