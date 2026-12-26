# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# SysV AMD64 args:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
#   stack (relative to original rsp at entry, i.e. rsp value right after 'call'):
#     [rsp+8]=A  [rsp+16]=B  [rsp+24]=F  [rsp+32]=C  [rsp+40]=D  [rsp+48]=G
#
# E = A(ni x nk) * B(nk x nj)
# F = C(nj x nm) * D(nm x nl)
# G = E(ni x nj) * F(nj x nl)

.text
.globl mm3
.type mm3,@function

mm3:
    # Load the 6 stack arguments BEFORE touching rsp, using original return-address-relative offsets.
    movq 8(%rsp), %rax     # A
    movq 16(%rsp), %r11    # B
    movq 24(%rsp), %r14    # F
    movq 32(%rsp), %r13    # C
    movq 40(%rsp), %r12    # D
    movq 48(%rsp), %r10    # G

    push %rbp
    push %rbx
    push %r15
    push %r12       # D
    push %r13       # C
    push %r14       # F
    push %r10       # G
    # 7 pushes = 56 bytes, plus 8 bytes retaddr = 64 bytes total before, stack 16-aligned
    # (56+8=64, multiple of 16) good.

    # Now save register args (ni,nj,nk,nl,nm,E) into callee-saved regs we have free: rbp, rbx, r15
    # We need 6 values: ni(rdi), nj(rsi), nk(rdx), nl(rcx), nm(r8), E(r9)
    # Available callee-saved not yet used for stack vals: rbp, rbx, r15 -> only 3, not enough.
    # So keep some in their original argument registers across the calls (rdi, rsi, rdx, rcx, r8, r9 untouched by us except as scratch inside loops where we use r8,r9,rdx... careful)

    # Strategy: store ni,nj,nk,nl,nm,E on the stack in fresh slots.
    sub $48, %rsp
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm
    movq %r9, 40(%rsp)   # E

    # A is in %rax, B is in %r11 ; stash them too since rax/r11 will be scratch
    movq %rax, %rbp      # A -> rbp
    movq %r11, %rbx      # B -> rbx
    # G, F, C, D are on stack at (from before the sub $48): now shifted by +48
    # original pushes (after 3 fixed pushes): order pushed: D, C, F, G (last pushed = top)
    # stack right after those 4 pushes (before sub $48):
    #   [rsp+0] = G
    #   [rsp+8] = F
    #   [rsp+16] = C
    #   [rsp+24] = D
    # after sub $48, these are at +48:
    #   G: 48(%rsp)
    #   F: 56(%rsp)
    #   C: 64(%rsp)
    #   D: 72(%rsp)

    # Load ni,nj,nk,nl,nm,E into working regs for step1
    movq 0(%rsp), %r10    # ni
    movq 8(%rsp), %r9     # nj
    movq 16(%rsp), %r15   # nk
    movq 40(%rsp), %r14   # E

    # ---------------- Step 1: E = A * B ----------------
    # A in rbp, B in rbx, E in r14
    # for i in [0, ni): for j in [0, nj): E[i*nj+j] = sum_k A[i*nk+k]*B[k*nj+j]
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
    movq 64(%rsp), %rbp     # C
    movq 72(%rsp), %rbx     # D
    movq 56(%rsp), %r14     # F
    movq 8(%rsp), %r10      # nj  (outer loop bound)
    movq 24(%rsp), %r9      # nl
    movq 32(%rsp), %r15     # nm

    xorq %rax, %rax          # i = 0
.L2_i:
    cmpq %r10, %rax           # i < nj
    jge .L2_end
    xorq %rcx, %rcx          # j = 0
.L2_j:
    cmpq %r9, %rcx            # j < nl
    jge .L2_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L2_k:
    cmpq %r15, %rdx           # k < nm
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
    movq 56(%rsp), %rbx      # F
    movq 48(%rsp), %r14      # G
    movq 0(%rsp), %r10       # ni
    movq 8(%rsp), %r15       # nj
    movq 24(%rsp), %r9       # nl

    xorq %rax, %rax          # i = 0
.L3_i:
    cmpq %r10, %rax           # i < ni
    jge .L3_end
    xorq %rcx, %rcx          # j = 0
.L3_j:
    cmpq %r9, %rcx            # j < nl
    jge .L3_j_end
    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rdx, %rdx          # k = 0
.L3_k:
    cmpq %r15, %rdx           # k < nj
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

    add $48, %rsp
    pop %r10
    pop %r14
    pop %r13
    pop %r12
    pop %r15
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
