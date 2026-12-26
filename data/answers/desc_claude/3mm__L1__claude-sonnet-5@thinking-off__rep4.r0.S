# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# stack (at entry): [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G

    .text
    .globl mm3
    .type mm3, @function
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes = 48 bytes. Save all args into a local area on stack.
    subq $96, %rsp
    # local layout (offsets from current rsp):
    # 0: ni  8: nj  16: nk  24: nl  32: nm
    # 40: E  48: A  56: B  64: F  72: C  80: D  88: G
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8,  32(%rsp)
    movq %r9,  40(%rsp)
    # original stack args are now at [rsp + 96+48 + 8] etc. because we pushed 48
    # and subq 96 more => total displacement = 144 from entry rsp.
    movq 144+8(%rsp), %rax   # A
    movq 144+16(%rsp), %rbx  # B
    movq 144+24(%rsp), %rcx  # F
    movq 144+32(%rsp), %rdx  # C
    movq 144+40(%rsp), %rsi  # D
    movq 144+48(%rsp), %rdi  # G
    movq %rax, 48(%rsp)
    movq %rbx, 56(%rsp)
    movq %rcx, 64(%rsp)
    movq %rdx, 72(%rsp)
    movq %rsi, 80(%rsp)
    movq %rdi, 88(%rsp)

    # ---------------- Phase 1: E = A * B ----------------
    # E:[40] A:[48] B:[56]  sizes ni:[0] nj:[8] nk:[16]
    movq 0(%rsp), %r12      # ni
    movq 8(%rsp), %r13      # nj
    movq 16(%rsp), %r14     # nk
    movq 48(%rsp), %r8      # A base
    movq 56(%rsp), %r9      # B base
    movq 40(%rsp), %r10     # E base

    xorq %rbp, %rbp          # i = 0
.e_i_loop:
    cmpq %r12, %rbp
    jge .e_i_done

    movq %rbp, %r15
    imulq %r14, %r15
    leaq (%r8,%r15,8), %r11   # Arow = A + i*nk  (pointer)

    xorq %rbx, %rbx           # j = 0
.e_j_loop:
    cmpq %r13, %rbx
    jge .e_j_done

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx           # k = 0
.e_k_loop:
    cmpq %r14, %rcx
    jge .e_k_done
    vmovsd (%r11,%rcx,8), %xmm1    # A[i][k]
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    vmovsd (%r9,%rdx,8), %xmm2     # B[k][j]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    jmp .e_k_loop
.e_k_done:
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    vmovsd %xmm0, (%r10,%rdx,8)    # E[i][j]
    incq %rbx
    jmp .e_j_loop
.e_j_done:
    incq %rbp
    jmp .e_i_loop
.e_i_done:

    # ---------------- Phase 2: F = C * D ----------------
    # F:[64] C:[72] D:[80]  sizes nj:[8] nl:[24] nm:[32]
    movq 8(%rsp), %r12       # nj (rows of C/F)
    movq 24(%rsp), %r13      # nl (cols of D/F)
    movq 32(%rsp), %r14      # nm (inner dim)
    movq 72(%rsp), %r8       # C base
    movq 80(%rsp), %r9       # D base
    movq 64(%rsp), %r10      # F base

    xorq %rbp, %rbp           # i = 0
.f_i_loop:
    cmpq %r12, %rbp
    jge .f_i_done

    movq %rbp, %r15
    imulq %r14, %r15
    leaq (%r8,%r15,8), %r11   # Crow = C + i*nm

    xorq %rbx, %rbx            # j = 0
.f_j_loop:
    cmpq %r13, %rbx
    jge .f_j_done

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx            # k = 0
.f_k_loop:
    cmpq %r14, %rcx
    jge .f_k_done
    vmovsd (%r11,%rcx,8), %xmm1     # C[i][k]
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    vmovsd (%r9,%rdx,8), %xmm2      # D[k][j]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    jmp .f_k_loop
.f_k_done:
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    vmovsd %xmm0, (%r10,%rdx,8)     # F[i][j]
    incq %rbx
    jmp .f_j_loop
.f_j_done:
    incq %rbp
    jmp .f_i_loop
.f_i_done:

    # ---------------- Phase 3: G = E * F ----------------
    # G:[88] E:[40] F:[64]  sizes ni:[0] nl:[24] nj(inner):[8]
    movq 0(%rsp), %r12        # ni
    movq 24(%rsp), %r13       # nl
    movq 8(%rsp), %r14        # nj (inner dim)
    movq 40(%rsp), %r8        # E base
    movq 64(%rsp), %r9        # F base
    movq 88(%rsp), %r10       # G base

    xorq %rbp, %rbp            # i = 0
.g_i_loop:
    cmpq %r12, %rbp
    jge .g_i_done

    movq %rbp, %r15
    imulq %r14, %r15
    leaq (%r8,%r15,8), %r11    # Erow = E + i*nj

    xorq %rbx, %rbx             # j = 0
.g_j_loop:
    cmpq %r13, %rbx
    jge .g_j_done

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rcx, %rcx             # k = 0
.g_k_loop:
    cmpq %r14, %rcx
    jge .g_k_done
    vmovsd (%r11,%rcx,8), %xmm1      # E[i][k]
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    vmovsd (%r9,%rdx,8), %xmm2       # F[k][j]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    jmp .g_k_loop
.g_k_done:
    movq %rbp, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    vmovsd %xmm0, (%r10,%rdx,8)      # G[i][j]
    incq %rbx
    jmp .g_j_loop
.g_j_done:
    incq %rbp
    jmp .g_i_loop
.g_i_done:

    addq $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3
