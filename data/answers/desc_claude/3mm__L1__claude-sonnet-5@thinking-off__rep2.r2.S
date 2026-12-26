# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# SysV AMD64 args:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   stack (at entry, right after 'call'):
#     8(%rsp)=A  16(%rsp)=B  24(%rsp)=F  32(%rsp)=C  40(%rsp)=D  48(%rsp)=G
#
# E = A(ni x nk) * B(nk x nj)
# F = C(nj x nm) * D(nm x nl)
# G = E(ni x nj) * F(nj x nl)

.text
.globl mm3
.type mm3,@function

mm3:
    # Read stack args before modifying rsp
    movq 8(%rsp), %rax     # A
    movq 16(%rsp), %r11    # B
    movq 24(%rsp), %r14    # F
    movq 32(%rsp), %r15    # C
    movq 40(%rsp), %r12    # D
    movq 48(%rsp), %r13    # G

    push %rbp
    push %rbx
    push %r12              # D
    push %r13              # G
    push %r14              # F
    push %r15              # C
    # 6 pushes (48 bytes) + 8 bytes retaddr = 56; need (56 + sub) % 16 == 0
    sub $56, %rsp           # total offset from call-time rsp: 56+48+8 = 112 (mult of 16)

    # Scratch area layout (low to high):
    #  0: ni
    #  8: nj
    # 16: nk
    # 24: nl
    # 32: nm
    # 40: E
    # 48: unused (padding)
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E

    movq %rax, %rbp      # A
    movq %r11, %rbx      # B

    # Saved pointers (pushed order: rbp,rbx,r12(D),r13(G),r14(F),r15(C))
    # After the 6 pushes, before "sub $56": [rsp+0]=C [rsp+8]=F [rsp+16]=G [rsp+24]=D [rsp+32]=rbx [rsp+40]=rbp
    # After "sub $56" add 56 to each:
    #   C: 56(%rsp)
    #   F: 64(%rsp)
    #   G: 72(%rsp)
    #   D: 80(%rsp)

    # ---------------- Step 1: E = A * B ----------------
    movq 0(%rsp), %r10    # ni
    movq 8(%rsp), %r9     # nj
    movq 16(%rsp), %r15   # nk
    movq 40(%rsp), %r14   # E

    xorq %rax, %rax          # i = 0
.L1_i:
    cmpq %r10, %rax
    jge .L1_end
    xorq %rcx, %rcx          # j = 0
.L1_j:
    cmpq %r9, %rcx
    jge .L1_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L1_k:
    cmpq %r15, %rdx
    jge .L1_k_end
    movq %rax, %r8
    imulq %r15, %r8
    addq %rdx, %r8
    vmovsd (%rbp,%r8,8), %xmm1    # A[i*nk+k]
    movq %rdx, %r11
    imulq %r9, %r11
    addq %rcx, %r11
    vmovsd (%rbx,%r11,8), %xmm2   # B[k*nj+j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L1_k
.L1_k_end:
    movq %rax, %r8
    imulq %r9, %r8
    addq %rcx, %r8
    vmovsd %xmm0, (%r14,%r8,8)
    incq %rcx
    jmp .L1_j
.L1_j_end:
    incq %rax
    jmp .L1_i
.L1_end:

    # ---------------- Step 2: F = C * D ----------------
    # for i in [0,nj): for j in [0,nl): F[i*nl+j] = sum_k C[i*nm+k]*D[k*nl+j]
    movq 56(%rsp), %rbp     # C
    movq 80(%rsp), %rbx     # D
    movq 64(%rsp), %r14     # F
    movq 8(%rsp), %r10      # nj (outer loop bound)
    movq 24(%rsp), %r9      # nl
    movq 32(%rsp), %r15     # nm

    xorq %rax, %rax          # i = 0
.L2_i:
    cmpq %r10, %rax
    jge .L2_end
    xorq %rcx, %rcx          # j = 0
.L2_j:
    cmpq %r9, %rcx
    jge .L2_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L2_k:
    cmpq %r15, %rdx
    jge .L2_k_end
    movq %rax, %r8
    imulq %r15, %r8
    addq %rdx, %r8
    vmovsd (%rbp,%r8,8), %xmm1    # C[i*nm+k]
    movq %rdx, %r11
    imulq %r9, %r11
    addq %rcx, %r11
    vmovsd (%rbx,%r11,8), %xmm2   # D[k*nl+j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L2_k
.L2_k_end:
    movq %rax, %r8
    imulq %r9, %r8
    addq %rcx, %r8
    vmovsd %xmm0, (%r14,%r8,8)
    incq %rcx
    jmp .L2_j
.L2_j_end:
    incq %rax
    jmp .L2_i
.L2_end:

    # ---------------- Step 3: G = E * F ----------------
    # for i in [0,ni): for j in [0,nl): G[i*nl+j] = sum_k E[i*nj+k]*F[k*nl+j]
    movq 40(%rsp), %rbp      # E
    movq 64(%rsp), %rbx      # F
    movq 72(%rsp), %r14      # G
    movq 0(%rsp), %r10       # ni
    movq 8(%rsp), %r15       # nj
    movq 24(%rsp), %r9       # nl

    xorq %rax, %rax          # i = 0
.L3_i:
    cmpq %r10, %rax
    jge .L3_end
    xorq %rcx, %rcx          # j = 0
.L3_j:
    cmpq %r9, %rcx
    jge .L3_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L3_k:
    cmpq %r15, %rdx
    jge .L3_k_end
    movq %rax, %r8
    imulq %r15, %r8
    addq %rdx, %r8
    vmovsd (%rbp,%r8,8), %xmm1    # E[i*nj+k]
    movq %rdx, %r11
    imulq %r9, %r11
    addq %rcx, %r11
    vmovsd (%rbx,%r11,8), %xmm2   # F[k*nl+j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    jmp .L3_k
.L3_k_end:
    movq %rax, %r8
    imulq %r9, %r8
    addq %rcx, %r8
    vmovsd %xmm0, (%r14,%r8,8)
    incq %rcx
    jmp .L3_j
.L3_j_end:
    incq %rax
    jmp .L3_i
.L3_end:

    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
