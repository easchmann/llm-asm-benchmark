.globl mm3
.text

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments
    # After 6 pushes, stack layout: rsp+0..47 saved regs
    # Original stack args at rsp+48,56,64,72,80,88
    movq 48(%rsp), %rax     # A
    movq 56(%rsp), %r10     # B
    movq 64(%rsp), %r11     # F (temporary, will be stored)
    movq 72(%rsp), %r12     # C
    movq 80(%rsp), %r13     # D
    movq 88(%rsp), %r14     # G

    # Store loaded pointers in callee-saved regs we control
    # Use r12-r15 for C,D,G and save original for others
    pushq %r12              # C (temporarily)
    pushq %r13              # D
    pushq %r14              # G
    movq %rax, %r12         # A
    movq %r10, %r13         # B
    movq %r11, %r14         # F (scratch)
    popq %r15               # G
    popq %r10               # D
    popq %r11               # C

    # Now we have:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # r12=A, r13=B, r14=F, r11=C, r10=D, r15=G

    # ========== Product 1: E = A * B (ni×nk × nk×nj → ni×nj) ==========
    movq %rdi, %rbx         # i = 0
.L1_outer:
    cmpq %rdi, %rbx
    jge .L1_done

    # Zero row i of E (length nj)
    movq %r9, %rax          # E row pointer
    imulq %rsi, %rbx        # i*nj (use rbx as offset)
    movq %rsi, %rbp         # j loop counter
    xorl %ecx, %ecx
.L1_zero:
    cmpq %rcx, %rbp
    jle .L1_zero_done
    movl $0, (%rax,%rcx,8)
    incq %rcx
    jmp .L1_zero
.L1_zero_done:
    movq %rbx, %rax         # restore i for outer loop

    # r13 = B, rdx = nk, rsi = nj
    # For k in 0..nk-1
    xorl %ecx, %ecx         # k = 0
.L1_k:
    cmpq %rdx, %rcx
    jge .L1_next_i

    # Load A[i* nk + k] into ymm0
    leaq (%r12,%rax,8), %rdi   # A + i*nk*8
    movq %rcx, %r10
    vbroadcastsd (%rdi,%r10,8), %ymm0

    # For j in 0..nj-1: E[i,j] += A[i,k]*B[k,j]
    xorl %ebp, %ebp         # j = 0
.L1_j:
    cmpq %rsi, %rbp
    jge .L1_j_done

    # Load B[k,j], multiply, add to E[i,j]
    movq %rcx, %r10
    imulq %rsi, %r10        # k*nj
    addq %rbp, %r10         # k*nj + j
    leaq (%r13,%r10,8), %rdi # B + (k*nj+j)*8
    vmovsd (%rdi), %xmm1
    vfmadd231sd (%rax,%rbp,8), %xmm1, %xmm0  # E[i,j] += A[i,k]*B[k,j]
    vmovsd %xmm0, (%rax,%rbp,8)

    incq %rbp
    jmp .L1_j
.L1_j_done:

    incq %rcx
    jmp .L1_k
.L1_next_i:
    incq %rbx
    jmp .L1_outer
.L1_done:

    # ========== Product 2: F = C * D (nj×nm × nm×nl → nj×nl) ==========
    movq %rsi, %rbx         # i = 0 (rows of F, nj)
    movq %rcx, %rdi         # save nl
    movq %r8, %rdx          # nm

.L2_outer:
    cmpq %rsi, %rbx
    jge .L2_done

    # Zero row i of F (length nl)
    movq %r14, %rax         # F row pointer
    imulq %rcx, %rbx        # i*nl
    xorl %ebp, %ebp
.L2_zero:
    cmpq %rcx, %rbp
    jge .L2_zero_done
    movl $0, (%rax,%rbp,8)
    incq %rbp
    jmp .L2_zero
.L2_zero_done:
    movq %rbx, %rax         # offset for row i

    # k loop
    xorl %r8d, %r8d         # k = 0
.L2_k:
    cmpq %rdx, %r8
    jge .L2_next_i

    # Load C[i*nm + k]
    movq %rax, %r10
    imulq %rdx, %r10        # i*nm
    addq %r8, %r10
    leaq (%r11,%r10,8), %rdi # C + ...
    vbroadcastsd (%rdi), %ymm0

    # j loop over nl
    xorl %ebp, %ebp
.L2_j:
    cmpq %rcx, %rbp
    jge .L2_j_done

    # D[k*nl + j]
    movq %r8, %r10
    imulq %rcx, %r10        # k*nl
    addq %rbp, %r10
    leaq (%r10,%r10,8), %r10 # *8
    vmovsd (%r10), %xmm1    # D[k*nl+j]
    vfmadd231sd (%rax,%rbp,8), %xmm1, %xmm0
    vmovsd %xmm0, (%rax,%rbp,8)

    incq %rbp
    jmp .L2_j
.L2_j_done:

    incq %r8
    jmp .L2_k
.L2_next_i:
    incq %rbx
    jmp .L2_outer
.L2_done:

    # ========== Product 3: G = E * F (ni×nj × nj×nl → ni×nl) ==========
    movq %rdi, %rbx         # save nl
    movq %rsi, %rcx         # nj
    movq %rdi, %rsi         # nl
    movq %r9, %r14          # E
    movq %r9, %r15          # reuse for G? Need E and F

    # Use r12=E, r13=F, r15=G (all pointers already set)
    # rbx = ni row loop
    xorl %ebx, %ebx
.L3_outer:
    cmpq %rdi, %rbx
    jge .L3_done

    # Zero row i of G (length nl)
    movq %r15, %rax         # G
    imulq %rsi, %rbx        # i*nl
    xorl %ebp, %ebp
.L3_zero:
    cmpq %rsi, %rbp
    jge .L3_zero_done
    movl $0, (%rax,%rbp,8)
    incq %rbp
    jmp .L3_zero
.L3_zero_done:
    movq %rbx, %rax

    # k loop over nj
    xorl %r8d, %r8d         # k=0
.L3_k:
    cmpq %rcx, %r8
    jge .L3_next_i

    # E[i*nj + k]
    movq %rax, %r10
    imulq %rcx, %r10        # i*nj
    addq %r8, %r10
    leaq (%r12,%r10,8), %rdi
    vbroadcastsd (%rdi), %ymm0

    # j loop over nl
    xorl %ebp, %ebp
.L3_j:
    cmpq %rsi, %rbp
    jge .L3_j_done

    # F[k*nl + j]
    movq %r8, %r10
    imulq %rsi, %r10        # k*nl
    addq %rbp, %r10
    leaq (%r13,%r10,8), %rdi
    vmovsd (%rdi), %xmm1
    vfmadd231sd (%rax,%rbp,8), %xmm1, %xmm0
    vmovsd %xmm0, (%rax,%rbp,8)

    incq %rbp
    jmp .L3_j
.L3_j_done:

    incq %r8
    jmp .L3_k
.L3_next_i:
    incq %rbx
    jmp .L3_outer
.L3_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
