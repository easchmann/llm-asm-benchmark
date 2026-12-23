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

    # Load stack pointers
    # After 6 pushes: stack args at rsp+48,56,...,88
    # A at 48(%rsp), B at 56(%rsp), F at 64(%rsp)
    # C at 72(%rsp), D at 80(%rsp), G at 88(%rsp)

    # Save pointers in caller-saved that are free
    # r10 = F, r11 = G
    movq 64(%rsp), %r10    # F
    movq 88(%rsp), %r11    # G

    # ========== Product 1: E = A * B ==========
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Use rbx=i, rbp=k, r12 = A base, r13 = B base
    movq 48(%rsp), %r12    # A
    movq 56(%rsp), %r13    # B

    xorl %ebx, %ebx        # i=0
.L1_i:
    cmpq %rdi, %rbx
    jge .L1_done

    # Zero row i of E (length nj)
    movq %rsi, %rax        # nj
    imulq %rbx, %rax       # i*nj
    leaq (%r9,%rax,8), %r14 # &E[i][0]

    xorl %ecx, %ecx
.L1_zero:
    cmpq %rsi, %rcx
    jge .L1_zero_done
    movl $0, (%r14,%rcx,8)
    incq %rcx
    jmp .L1_zero
.L1_zero_done:
    # r14 = row of E

    # Compute &A[i][0] = A + (i*nk)*8
    movq %rdx, %rax        # nk
    imulq %rbx, %rax       # i*nk
    leaq (%r12,%rax,8), %r15 # &A[i][0]

    # k loop
    xorl %ebp, %ebp        # k=0
.L1_k:
    cmpq %rdx, %rbp
    jge .L1_i_next

    # Load A[i][k]
    vbroadcastsd (%r15,%rbp,8), %ymm0

    # j loop over nj
    xorl %ecx, %ecx
.L1_j:
    cmpq %rsi, %rcx
    jge .L1_j_done

    # B[k][j] = B_base + (k*nj+j)*8
    movq %rbp, %rax        # k
    imulq %rsi, %rax       # k*nj
    addq %rcx, %rax
    leaq (%r13,%rax,8), %rax

    vmovsd (%rax), %xmm1
    vmovsd (%r14,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r14,%rcx,8)

    incq %rcx
    jmp .L1_j
.L1_j_done:
    incq %rbp
    jmp .L1_k
.L1_i_next:
    incq %rbx
    jmp .L1_i
.L1_done:

    # ========== Product 2: F = C * D ==========
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # r10 = F base
    # C at 72(%rsp), D at 80(%rsp)
    movq 72(%rsp), %r12    # C
    movq 80(%rsp), %r13    # D

    # Use rbx=i (0..nj-1), rbp=k (0..nm-1)
    xorl %ebx, %ebx
.L2_i:
    cmpq %rsi, %rbx        # compare i with nj
    jge .L2_done

    # Zero row i of F (length nl)
    movq %rcx, %rax        # nl
    imulq %rbx, %rax       # i*nl
    leaq (%r10,%rax,8), %r14 # &F[i][0]

    xorl %r11d, %r11d
.L2_zero:
    cmpq %rcx, %r11
    jge .L2_zero_done
    movl $0, (%r14,%r11,8)
    incq %r11
    jmp .L2_zero
.L2_zero_done:

    # Compute &C[i][0] = C + (i*nm)*8
    movq %r8, %rax         # nm
    imulq %rbx, %rax       # i*nm
    leaq (%r12,%rax,8), %r15 # &C[i][0]

    # k loop over nm
    xorl %ebp, %ebp        # k=0
.L2_k:
    cmpq %r8, %rbp
    jge .L2_i_next

    # C[i][k]
    vbroadcastsd (%r15,%rbp,8), %ymm0

    # j loop over nl
    xorl %r11d, %r11d
.L2_j:
    cmpq %rcx, %r11
    jge .L2_j_done

    # D[k][j] = D_base + (k*nl+j)*8
    movq %rbp, %rax        # k
    imulq %rcx, %rax       # k*nl
    addq %r11, %rax
    leaq (%r13,%rax,8), %rax

    vmovsd (%rax), %xmm1
    vmovsd (%r14,%r11,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r14,%r11,8)

    incq %r11
    jmp .L2_j
.L2_j_done:
    incq %rbp
    jmp .L2_k
.L2_i_next:
    incq %rbx
    jmp .L2_i
.L2_done:

    # ========== Product 3: G = E * F ==========
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # E base = r9, F base = r10, G base = r11 (88(%rsp))
    movq 88(%rsp), %r11    # G base

    # Use rbx=i (0..ni-1), rbp=k (0..nj-1)
    xorl %ebx, %ebx
.L3_i:
    cmpq %rdi, %rbx
    jge .L3_done

    # Zero row i of G (length nl)
    movq %rcx, %rax        # nl
    imulq %rbx, %rax       # i*nl
    leaq (%r11,%rax,8), %r14 # &G[i][0]

    xorl %r12d, %r12d
.L3_zero:
    cmpq %rcx, %r12
    jge .L3_zero_done
    movl $0, (%r14,%r12,8)
    incq %r12
    jmp .L3_zero
.L3_zero_done:

    # Compute &E[i][0] = E + (i*nj)*8
    movq %rsi, %rax        # nj
    imulq %rbx, %rax       # i*nj
    leaq (%r9,%rax,8), %r15 # &E[i][0]

    # k loop over nj
    xorl %ebp, %ebp        # k=0
.L3_k:
    cmpq %rsi, %rbp
    jge .L3_i_next

    # E[i][k]
    vbroadcastsd (%r15,%rbp,8), %ymm0

    # j loop over nl
    xorl %r12d, %r12d
.L3_j:
    cmpq %rcx, %r12
    jge .L3_j_done

    # F[k][j] = F_base + (k*nl+j)*8
    movq %rbp, %rax        # k
    imulq %rcx, %rax       # k*nl
    addq %r12, %rax
    leaq (%r10,%rax,8), %rax

    vmovsd (%rax), %xmm1
    vmovsd (%r14,%r12,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r14,%r12,8)

    incq %r12
    jmp .L3_j
.L3_j_done:
    incq %rbp
    jmp .L3_k
.L3_i_next:
    incq %rbx
    jmp .L3_i
.L3_done:

    # Restore
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
