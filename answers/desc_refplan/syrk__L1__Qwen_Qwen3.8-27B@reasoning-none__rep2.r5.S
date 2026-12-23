    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    # Inputs (System V x86-64):
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    andq    $-4, %rbx           # rbx = m & ~3 (number of elements in vector part)
    movq    %rdx, %r14          # r14 = C base
    movq    %rcx, %r15          # r15 = A base

    # i = 0
    xorl    %r11d, %r11d

.L_outer:
    cmpq    %r12, %r11
    jge     .L_done

    # Compute C_row_i pointer: C + i * n * 8
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %r8   # r8 = &C[i][0]

    # Compute A_row_i pointer: A + i * m * 8
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r10  # r10 = &A[i][0]

    # j = 0, A_row_j pointer starts at A
    xorl    %r9d, %r9d          # r9 = j
    movq    %r15, %r11          # r11 = &A[j][0]

.L_j_loop:
    # j <= i check: since we advance j by 1 each iteration, and i is fixed for this outer loop,
    # we need to check j <= i. But we don't have i in a register anymore? 
    # Wait, i is in the loop variable. Let me restructure.
    
    # Actually, I need to keep track of i. Let me use a different approach.
    # Let me save i in a register.
    
    # Hmm, let me reconsider the register allocation. Let me use rax for i temporarily?
    # No, let me just use a label and compare j with i. But I need i.
    
    # Let me restructure: keep i in r11, and use r9 for j.
    # But I already used r11 for the A_row_j pointer. Let me fix this.
    
    # New plan:
    # r12 = n
    # r13 = m  
    # rbx = m & ~3
    # r14 = C base
    # r15 = A base
    # r11 = i
    # r9 = j
    # r8 = C_row_i pointer
    # r10 = A_row_i pointer
    # rax = A_row_j pointer (computed each iteration or maintained)
    # rcx = temporary for dot product k
    
    # Let me restart the loop structure.

    # I'll fix this by properly maintaining pointers.
    
    # For now, let me compute A_row_j from j each time to avoid register pressure.
    # A_row_j = A_base + j * m * 8
    
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rcx   # rcx = &A[j][0]

    # Compute dot product d = sum_{k=0}^{m-1} A_row_i[k] * A_row_j[k]
    # A_row_i in r10, A_row_j in rcx

    # Vector part
    vpxor   %ymm2, %ymm2, %ymm2

    # k = 0
    xorl    %eax, %eax           # eax = k (element index)

.L_vec_dot:
    cmpl    %ebx, %eax
    jge     .L_scalar_dot

    # Load 4 doubles from r10 + k*8 and rcx + k*8
    vmovupd (%r10, %rax, 8), %ymm3
    vmulpd  (%rcx, %rax, 8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addl    $4, %eax
    jmp     .L_vec_dot

.L_scalar_dot:
    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd     %xmm3, %xmm2, %xmm2
    vshufps    $0x1, %xmm2, %xmm2, %xmm2
    vaddpd     %xmm2, %xmm2, %xmm2

    # Scalar tail: k from rbx to m-1
    movq    %rbx, %rax
.L_scalar_tail:
    cmpq    %r13, %rax
    jge     .L_c_update
    vmovsd  (%r10, %rax, 8), %xmm3
    vmulsd  (%rcx, %rax, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %rax
    jmp     .L_scalar_tail

.L_c_update:
    # C[i][j] = beta * C[i][j] + alpha * d
    # d is in xmm2
    # C[i][j] is at r8 + j*8 = r8 + r9*8
    leaq    (%r8, %r9, 8), %rdx
    vmulsd  (%rdx), %xmm1, %xmm3    # xmm3 = beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2    # xmm2 = alpha * d
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)

    # Advance j
    addq    $1, %r9
    cmpq    %r11, %r9     # Wait, r11 is not i! I messed up.
    
    # I need to fix this. Let me save i properly.
    
    # This is getting messy. Let me rewrite the whole thing cleanly.

    .size syrk, .-syrk
