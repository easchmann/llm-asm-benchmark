    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    # Inputs (System V x86-64):
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    pushq   %rbx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13

    # Save arguments
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %rbx          # rbx = m
    andq    $-4, %rbx           # rbx = m & ~3 (number of elements in vector part)

    movq    %rdx, %r13          # r13 = C base
    movq    %rcx, %r9           # r9 = A base (will be used as A_row_j)

    # i = 0
    xorl    %r11d, %r11d

.L_outer:
    cmpq    %r12, %r11
    jge     .L_done

    # Compute C_row_i pointer: C + i * n * 8
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %r8   # r8 = &C[i][0]

    # Compute A_row_i pointer: A + i * m * 8
    # We need original m, but we overwrote rbx. Let's recalculate or save it.
    # Actually, we have r12 = n, rbx = m & ~3. We lost original m.
    # Let's save original m in a different register or recalculate.
    # Since m = rbx + (m % 4), and we don't have m%4 easily, let's just save m.
    
    # Oops, I overwrote rbx. Let me fix this.
    # I should have saved m in a callee-saved register.
    
    # Let me restart with proper register allocation.

    .size syrk, .-syrk
    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Inputs (System V x86-64):
    # rdi = n, rsi = m, rdx = C, rcx = A
    # xmm0 = alpha, xmm1 = beta

    pushq   %rbx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rsi, %rbx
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

    # j = 0, A_row_j = A
    xorl    %eax, %eax
    movq    %r15, %r11          # Wait, r11 is i. Let me use a different register for j.
    
    # Let me use rax for j, and r11 is already i. That's fine.
    # But I need to be careful not to overwrite rax when I need i.
    # i is in r11, j is in rax.

    # Actually, let me use r9 for j to be safe.
    xorl    %r9d, %r9d          # r9 = j

.L_j_loop:
    cmpq    %r11, %r9
    jg      .L_next_i

    # A_row_j = A + j * m * 8
    # Instead of computing each time, we can maintain a pointer.
    # Let me use r15 for A_row_j pointer.
    # But r15 is A base. Let me use a different register.
    
    # Let me restructure: use r15 for A_row_j pointer, and save A base elsewhere.
    # Or compute A_row_j each time.
    
    # For clarity, let me compute A_row_j pointer each iteration.
    # A_row_j = A_base + j * m * 8
    
    # But A_base is in r15. If I use r15 as A_row_j, I lose A_base.
    # Let me save A_base in r14? No, r14 is C_base.
    
    # Let me use r15 for A_base, and compute A_row_j on the fly or in a separate register.
    
    # Let me use rax for j, and compute A_row_j = A_base + j * m * 8 each time.
    # But that's expensive. Let me maintain a pointer.
    
    # Let me save A_base in r12? No, r12 is n.
    
    # OK, let me use this register allocation:
    # r12 = n
    # r13 = m
    # r14 = C_base
    # r15 = A_base
    # r11 = i
    # r9 = j
    # r8 = C_row_i pointer (&C[i][0])
    # r10 = A_row_i pointer (&A[i][0])
    # rbx = m & ~3
    # rax = temporary for k in dot product
    # We need a pointer for A_row_j. Let me use rdi? But rdi is caller-saved and we're done with it.
    # Or compute it each time.
    
    # For simplicity, let me compute A_row_j each time in rax.
    # But rax is used for k in the dot product. Let me use rcx for A_row_j pointer.
    # rcx is also caller-saved, but we're done with it.
    
    # Let me use rcx for A_row_j pointer.
    
    # Compute A_row_j = A_base + j * m * 8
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
    jmp     .L_j_loop

.L_next_i:
    addq    $1, %r11
    jmp     .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
