    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Stack args (7th-9th): B, C, D
    movq 8(%rsp), %r10              # B
    movq 16(%rsp), %r11             # C
    movq 24(%rsp), %rax             # D

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp
    movq %r11, 0(%rsp)              # spill C
    movq %rax, 8(%rsp)              # spill D

    movq %rdi, %r12                 # ni
    movq %rsi, %r13                 # nj
    movq %rdx, %r14                 # nk
    movq %rcx, %r15                 # nl
    movq %r8, %rbx                  # tmp
    movq %r9, %rbp                  # A

    # ---------------- Phase 1: tmp = (alpha*A) * B ----------------
    xorq %rdi, %rdi                 # i = 0
.Lp1_i:
    cmpq %r12, %rdi
    jge .Lp1_done

    movq %rdi, %rcx
    imulq %r13, %rcx
    leaq (%rbx,%rcx,8), %rcx        # rcx = &tmp[i*nj]

    movq %rdi, %r8
    imulq %r14, %r8
    leaq (%rbp,%r8,8), %r8          # r8  = &A[i*nk]

    leaq -1(%r13), %r11             # r11 = nj-1 (pair limit)

    # zero tmp row
    xorq %rdx, %rdx
    xorpd %xmm3, %xmm3
.Lp1_z:
    cmpq %r13, %rdx
    jge .Lp1_zd
    movsd %xmm3, (%rcx,%rdx,8)
    incq %rdx
    jmp .Lp1_z
.Lp1_zd:

    xorq %rsi, %rsi                 # k = 0
.Lp1_k:
    cmpq %r14, %rsi
    jge .Lp1_kd

    movsd (%r8,%rsi,8), %xmm2       # A[i,k]
    mulsd %xmm0, %xmm2              # a = alpha * A[i,k]
    unpcklpd %xmm2, %xmm2           # broadcast a

    movq %rsi, %r9
    imulq %r13, %r9
    leaq (%r10,%r9,8), %r9          # r9 = &B[k*nj]

    xorq %rdx, %rdx                 # j = 0
.Lp1_j2:
    cmpq %r11, %rdx
    jge .Lp1_jt
    movupd (%r9,%rdx,8), %xmm3      # B[k,j..j+1]
    mulpd %xmm2, %xmm3
    movupd (%rcx,%rdx,8), %xmm4     # tmp[i,j..j+1]
    addpd %xmm3, %xmm4
    movupd %xmm4, (%rcx,%rdx,8)
    addq $2, %rdx
    jmp .Lp1_j2
.Lp1_jt:
    cmpq %r13, %rdx
    jge .Lp1_jd
    movsd (%r9,%rdx,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rcx,%rdx,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rdx,8)
.Lp1_jd:
    incq %rsi
    jmp .Lp1_k
.Lp1_kd:
    incq %rdi
    jmp .Lp1_i
.Lp1_done:

    # ---------------- Phase 2: D = beta*D + tmp * C ----------------
    unpcklpd %xmm1, %xmm1           # broadcast beta
    xorq %rdi, %rdi                 # i = 0
.Lp2_i:
    cmpq %r12, %rdi
    jge .Lp2_done

    movq %rdi, %r8
    imulq %r15, %r8
    movq 8(%rsp), %rax              # D
    leaq (%rax,%r8,8), %r8          # r8 = &D[i*nl]

    leaq -1(%r15), %r11             # r11 = nl-1

    # D[i,:] *= beta
    xorq %rdx, %rdx
.Lp2_s2:
    cmpq %r11, %rdx
    jge .Lp2_st
    movupd (%r8,%rdx,8), %xmm3
    mulpd %xmm1, %xmm3
    movupd %xmm3, (%r8,%rdx,8)
    addq $2, %rdx
    jmp .Lp2_s2
.Lp2_st:
    cmpq %r15, %rdx
    jge .Lp2_sd
    movsd (%r8,%rdx,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%r8,%rdx,8)
.Lp2_sd:

    xorq %rsi, %rsi                 # k = 0
.Lp2_k:
    cmpq %r13, %rsi
    jge .Lp2_kend

    movq %rdi, %rcx
    imulq %r13, %rcx
    addq %rsi, %rcx
    movsd (%rbx,%rcx,8), %xmm2      # tmp[i*nj+k]
    unpcklpd %xmm2, %xmm2           # broadcast t

    movq %rsi, %r9
    imulq %r15, %r9
    movq 0(%rsp), %rcx              # C
    leaq (%rcx,%r9,8), %r9          # r9 = &C[k*nl]

    xorq %rdx, %rdx                 # j = 0
.Lp2_j2:
    cmpq %r11, %rdx
    jge .Lp2_jt
    movupd (%r9,%rdx,8), %xmm3
    mulpd %xmm2, %xmm3
    movupd (%r8,%rdx,8), %xmm4
    addpd %xmm3, %xmm4
    movupd %xmm4, (%r8,%rdx,8)
    addq $2, %rdx
    jmp .Lp2_j2
.Lp2_jt:
    cmpq %r15, %rdx
    jge .Lp2_jd
    movsd (%r9,%rdx,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%r8,%rdx,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%rdx,8)
.Lp2_jd:
    incq %rsi
    jmp .Lp2_k
.Lp2_kend:
    incq %rdi
    jmp .Lp2_i
.Lp2_done:

    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
