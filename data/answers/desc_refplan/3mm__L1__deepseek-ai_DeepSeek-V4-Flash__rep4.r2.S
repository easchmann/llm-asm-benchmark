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

    # Load stack pointers after 6 pushes (48 bytes)
    # A at 48(%rsp), B at 56(%rsp), F at 64(%rsp)
    # C at 72(%rsp), D at 80(%rsp), G at 88(%rsp)

    # ========== Product 1: E = A * B ==========
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Save original sizes/pointers we need later
    movq %rdi, %r10       # save ni
    movq %rsi, %r11       # save nj
    movq %rdx, %r12       # save nk
    movq %rcx, %r13       # save nl
    movq %r8, %r14        # save nm
    movq %r9, %r15        # save E base

    # Product 1 uses: rbx=i, rbp=k, r12=A base, r13=B base
    movq 48(%rsp), %r12   # A
    movq 56(%rsp), %r13   # B

    xorl %ebx, %ebx       # i=0
.L1_i:
    cmpq %rdi, %rbx
    jge .L1_done

    # Zero row i of E (length nj) using 8-byte stores
    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r9,%rax,8), %rbp  # &E[i][0]

    xorl %ecx, %ecx
.L1_zero:
    cmpq %rsi, %rcx
    jge .L1_zero_done
    movq $0, (%rbp,%rcx,8)
    incq %rcx
    jmp .L1_zero
.L1_zero_done:

    # &A[i][0] = A + (i*nk)*8
    movq %rdx, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r15 # &A[i][0]

    # k loop
    xorl %ebp, %ebp       # k=0
.L1_k:
    cmpq %rdx, %rbp
    jge .L1_i_next

    # Load A[i][k] and broadcast
    vbroadcastsd (%r15,%rbp,8), %ymm0

    # j loop over nj, vector part (4 at a time)
    movq %rsi, %rcx
    andq $-4, %rcx        # vector count
    xorl %eax, %eax
.L1_j_vec:
    cmpq %rcx, %rax
    jge .L1_j_tail_start

    # B[k][j] = B_base + (k*nj+j)*8
    movq %rbp, %rdi       # k
    imulq %rsi, %rdi      # k*nj
    addq %rax, %rdi
    leaq (%r13,%rdi,8), %rdi

    # Load 4 values from B[k][j..j+3]
    vmovupd (%rdi), %ymm1
    # Load current E[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)

    addq $4, %rax
    jmp .L1_j_vec

.L1_j_tail_start:
    # scalar tail
.L1_j_tail:
    cmpq %rsi, %rax
    jge .L1_j_done

    movq %rbp, %rdi
    imulq %rsi, %rdi
    addq %rax, %rdi
    leaq (%r13,%rdi,8), %rdi

    vmovsd (%rdi), %xmm1
    vmovsd (%r9,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r9,%rax,8)

    incq %rax
    jmp .L1_j_tail

.L1_j_done:
    incq %rbp
    jmp .L1_k

.L1_i_next:
    incq %rbx
    jmp .L1_i
.L1_done:

    # Restore sizes and E base
    movq %r10, %rdi
    movq %r11, %rsi
    movq %r12, %rdx
    movq %r13, %rcx
    movq %r14, %r8
    movq %r15, %r9

    # ========== Product 2: F = C * D ==========
    # Save E base for later
    movq %r9, %r15       # E base

    # Use rbx=i, rbp=k
    movq 72(%rsp), %r12  # C
    movq 80(%rsp), %r13  # D
    movq 64(%rsp), %r14  # F base

    xorl %ebx, %ebx       # i=0
.L2_i:
    cmpq %rsi, %rbx       # compare with nj
    jge .L2_done

    # Zero row i of F (length nl)
    movq %rcx, %rax
    imulq %rbx, %rax
    leaq (%r14,%rax,8), %rbp  # &F[i][0]

    xorl %eax, %eax
.L2_zero:
    cmpq %rcx, %rax
    jge .L2_zero_done
    movq $0, (%rbp,%rax,8)
    incq %rax
    jmp .L2_zero
.L2_zero_done:

    # &C[i][0] = C + (i*nm)*8
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %rbp  # &C[i][0]

    # k loop over nm
    xorl %eax, %eax       # k=0
.L2_k:
    cmpq %r8, %rax
    jge .L2_i_next

    vbroadcastsd (%rbp,%rax,8), %ymm0

    # j loop over nl, vector part
    movq %rcx, %rdi
    andq $-4, %rdi
    xorl %r9d, %r9d
.L2_j_vec:
    cmpq %rdi, %r9
    jge .L2_j_tail_start

    # D[k][j] = D_base + (k*nl+j)*8
    movq %rax, %r10
    imulq %rcx, %r10
    addq %r9, %r10
    leaq (%r13,%r10,8), %r10

    vmovupd (%r10), %ymm1
    vmovupd (%r14,%r9,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%r9,8)

    addq $4, %r9
    jmp .L2_j_vec

.L2_j_tail_start:
.L2_j_tail:
    cmpq %rcx, %r9
    jge .L2_j_done

    movq %rax, %r10
    imulq %rcx, %r10
    addq %r9, %r10
    leaq (%r13,%r10,8), %r10

    vmovsd (%r10), %xmm1
    vmovsd (%r14,%r9,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r14,%r9,8)

    incq %r9
    jmp .L2_j_tail

.L2_j_done:
    incq %rax
    jmp .L2_k

.L2_i_next:
    incq %rbx
    jmp .L2_i
.L2_done:

    # ========== Product 3: G = E * F ==========
    # rdi=ni, rsi=nj, rcx=nl, r15=E base, r14=F base
    movq 88(%rsp), %r13  # G base

    xorl %ebx, %ebx       # i=0
.L3_i:
    cmpq %rdi, %rbx
    jge .L3_done

    # Zero row i of G (length nl)
    movq %rcx, %rax
    imulq %rbx, %rax
    leaq (%r13,%rax,8), %rbp  # &G[i][0]

    xorl %eax, %eax
.L3_zero:
    cmpq %rcx, %rax
    jge .L3_zero_done
    movq $0, (%rbp,%rax,8)
    incq %rax
    jmp .L3_zero
.L3_zero_done:

    # &E[i][0] = E + (i*nj)*8
    movq %rsi, %rax
    imulq %rbx, %rax
    leaq (%r15,%rax,8), %rbp  # &E[i][0]

    # k loop over nj
    xorl %eax, %eax       # k=0
.L3_k:
    cmpq %rsi, %rax
    jge .L3_i_next

    vbroadcastsd (%rbp,%rax,8), %ymm0

    # j loop over nl, vector part
    movq %rcx, %rdi
    andq $-4, %rdi
    xorl %r9d, %r9d
.L3_j_vec:
    cmpq %rdi, %r9
    jge .L3_j_tail_start

    # F[k][j] = F_base + (k*nl+j)*8
    movq %rax, %r10
    imulq %rcx, %r10
    addq %r9, %r10
    leaq (%r14,%r10,8), %r10

    vmovupd (%r10), %ymm1
    vmovupd (%r13,%r9,8), %ymm2
    vmulpd %ymm1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r9,8)

    addq $4, %r9
    jmp .L3_j_vec

.L3_j_tail_start:
.L3_j_tail:
    cmpq %rcx, %r9
    jge .L3_j_done

    movq %rax, %r10
    imulq %rcx, %r10
    addq %r9, %r10
    leaq (%r14,%r10,8), %r10

    vmovsd (%r10), %xmm1
    vmovsd (%r13,%r9,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd %xmm2, (%r13,%r9,8)

    incq %r9
    jmp .L3_j_tail

.L3_j_done:
    incq %rax
    jmp .L3_k

.L3_i_next:
    incq %rbx
    jmp .L3_i
.L3_done:

    # Restore and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
