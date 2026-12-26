# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Args (SysV):
#  rdi = ni
#  rsi = nj
#  rdx = nk
#  rcx = nl
#  r8  = nm
#  r9  = E
#  [rsp+8]  = A
#  [rsp+16] = B
#  [rsp+24] = F
#  [rsp+32] = C
#  [rsp+40] = D
#  [rsp+48] = G
#
# E[i][j] = sum_k A[i][k]*B[k][j]      (ni x nk)*(nk x nj) -> ni x nj
# F[i][j] = sum_k C[i][k]*D[k][j]      (nj x nm)*(nm x nl) -> nj x nl
# G[i][j] = sum_k E[i][k]*F[k][j]      (ni x nj)*(nj x nl) -> ni x nl

    .text
    .globl mm3
    .type mm3,@function

mm3:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx
    push    %r8
    # stack layout now (after 6 pushes above the 6 regs/pointers):
    # we pushed: rdi(ni), rsi(nj), rdx(nk), rcx(nl), r8(nm)  -> 5 pushes = 40 bytes
    # Save callee pointer args into registers we control.

    # Load original stack args (A,B,F,C,D,G) which were above the return address
    # at entry. We need to account for the 6 pushes we already did before these.
    # At function entry, stack had:
    #  [rsp+8]  = A
    #  [rsp+16] = B
    #  [rsp+24] = F
    #  [rsp+32] = C
    #  [rsp+40] = D
    #  [rsp+48] = G
    # We have done 11 pushes so far (rbp,rbx,r12,r13,r14,r15,rdi,rsi,rdx,rcx,r8)
    # = 11*8 = 88 bytes added to rsp. So now:
    #  A is at [rsp+88+8]  = [rsp+96]
    #  B is at [rsp+88+16] = [rsp+104]
    #  F is at [rsp+88+24] = [rsp+112]
    #  C is at [rsp+88+32] = [rsp+120]
    #  D is at [rsp+88+40] = [rsp+128]
    #  G is at [rsp+88+48] = [rsp+136]

    movq    96(%rsp), %rax    # A
    movq    104(%rsp), %rbx   # B
    movq    112(%rsp), %r12   # F
    movq    120(%rsp), %r13   # C
    movq    128(%rsp), %r14   # D
    movq    136(%rsp), %r15   # G

    # Reload sizes from our pushed copies:
    # order pushed: rdi(ni) first... so stack top-down:
    # [rsp+0] = r8 (nm)
    # [rsp+8] = rcx (nl)
    # [rsp+16] = rdx (nk)
    # [rsp+24] = rsi (nj)
    # [rsp+32] = rdi (ni)
    movq    32(%rsp), %rdi    # ni
    movq    24(%rsp), %rsi    # nj
    movq    16(%rsp), %rdx    # nk
    movq    8(%rsp), %rcx     # nl
    movq    0(%rsp), %r8      # nm

    # We need E pointer too, originally in r9, but r9 got clobbered? No, r9 not pushed,
    # but we used r9 as arg reg originally - still holds E since not modified yet.
    # Actually r9 is caller-saved and we haven't touched it; it's still E.
    movq    %r9, %r10         # E pointer -> r10

    # Now we have:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r10 = E, rax = A, rbx = B, r12 = F, r13 = C, r14 = D, r15 = G

    # Save these into stable registers for the whole function body using more pushes.
    # Let's push everything we need onto the stack in known slots instead of juggling.
    # Reset: pop the 5 temporary pushes (ni..nm copies) since we've already read them.
    addq    $40, %rsp         # remove the 5 pushed values (r8,rcx,rdx,rsi,rdi copies)

    # Now stack: [rsp+0]=saved r15,...  standard callee-saved register save area remains.
    # Let's re-push the needed scalars/pointers in a clean, documented layout.
    push    %r10   # E       at [rsp+88] after push (we'll just track via offsets below)
    push    %rax   # A
    push    %rbx   # B
    push    %r12   # F
    push    %r13   # C
    push    %r14   # D
    push    %r15   # G
    push    %rdi   # ni
    push    %rsi   # nj
    push    %rdx   # nk
    push    %rcx   # nl
    push    %r8    # nm

    # Stack layout now (offsets from current rsp):
    #  0: nm
    #  8: nl
    # 16: nk
    # 24: nj
    # 32: ni
    # 40: G
    # 48: D
    # 56: C
    # 64: F
    # 72: B
    # 80: A
    # 88: E

    # ---------------------------------------------------------
    # Phase 1: E[i][j] = sum_k A[i][k]*B[k][j]   (ni x nk)*(nk x nj)
    # ---------------------------------------------------------
    movq    88(%rsp), %r10   # E
    movq    80(%rsp), %rax   # A
    movq    72(%rsp), %rbx   # B
    movq    32(%rsp), %rdi   # ni
    movq    16(%rsp), %rdx   # nk
    movq    24(%rsp), %rsi   # nj

    xorq    %r9, %r9         # i = 0
.L1_i_loop:
    cmpq    %rdi, %r9
    jge     .L1_done

    # zero E row i: pointer = E + i*nj
    movq    %r9, %r11
    imulq   %rsi, %r11
    leaq    (%r10,%r11,8), %r14   # r14 = &E[i][0]

    xorq    %r8, %r8   # j index for zeroing
    movq    %rsi, %rcx
.L1_zero_loop:
    cmpq    $4, %rcx
    jl      .L1_zero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r8,8)
    addq    $4, %r8
    subq    $4, %rcx
    jmp     .L1_zero_loop
.L1_zero_tail:
    cmpq    $0, %rcx
    jle     .L1_zero_done
    movq    $0, (%r14,%r8,8)
    incq    %r8
    decq    %rcx
    jmp     .L1_zero_tail
.L1_zero_done:

    # &A[i][0]
    movq    %r9, %r11
    imulq   %rdx, %r11
    leaq    (%rax,%r11,8), %r12   # r12 = &A[i][0]

    xorq    %rcx, %rcx   # k = 0
.L1_k_loop:
    cmpq    %rdx, %rcx
    jge     .L1_i_next

    vmovsd  (%r12,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1    # a = A[i][k]

    # &B[k][0]
    movq    %rcx, %r11
    imulq   %rsi, %r11
    leaq    (%rbx,%r11,8), %r15  # r15 = &B[k][0]

    xorq    %r8, %r8
    movq    %rsi, %r13
.L1_j_loop:
    cmpq    $4, %r13
    jl      .L1_j_tail
    vmovupd (%r14,%r8,8), %ymm2
    vmovupd (%r15,%r8,8), %ymm3
    vfmadd231pd %ymm1, %ymm3, %ymm2
    vmovupd %ymm2, (%r14,%r8,8)
    addq    $4, %r8
    subq    $4, %r13
    jmp     .L1_j_loop
.L1_j_tail:
    cmpq    $0, %r13
    jle     .L1_k_next
    vmovsd  (%r14,%r8,8), %xmm2
    vmovsd  (%r15,%r8,8), %xmm3
    vfmadd231sd %xmm1, %xmm3, %xmm2
    vmovsd  %xmm2, (%r14,%r8,8)
    incq    %r8
    decq    %r13
    jmp     .L1_j_tail
.L1_k_next:
    incq    %rcx
    jmp     .L1_k_loop

.L1_i_next:
    incq    %r9
    jmp     .L1_i_loop
.L1_done:

    # ---------------------------------------------------------
    # Phase 2: F[i][j] = sum_k C[i][k]*D[k][j]   (nj x nm)*(nm x nl)
    # ---------------------------------------------------------
    movq    64(%rsp), %r10   # F
    movq    56(%rsp), %rax   # C
    movq    48(%rsp), %rbx   # D
    movq    24(%rsp), %rdi   # nj  (rows of F)
    movq    0(%rsp), %rdx    # nm  (inner dim)
    movq    8(%rsp), %rsi    # nl  (cols of F)

    xorq    %r9, %r9
.L2_i_loop:
    cmpq    %rdi, %r9
    jge     .L2_done

    movq    %r9, %r11
    imulq   %rsi, %r11
    leaq    (%r10,%r11,8), %r14   # &F[i][0]

    xorq    %r8, %r8
    movq    %rsi, %rcx
.L2_zero_loop:
    cmpq    $4, %rcx
    jl      .L2_zero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r8,8)
    addq    $4, %r8
    subq    $4, %rcx
    jmp     .L2_zero_loop
.L2_zero_tail:
    cmpq    $0, %rcx
    jle     .L2_zero_done
    movq    $0, (%r14,%r8,8)
    incq    %r8
    decq    %rcx
    jmp     .L2_zero_tail
.L2_zero_done:

    movq    %r9, %r11
    imulq   %rdx, %r11
    leaq    (%rax,%r11,8), %r12    # &C[i][0]

    xorq    %rcx, %rcx
.L2_k_loop:
    cmpq    %rdx, %rcx
    jge     .L2_i_next

    vmovsd  (%r12,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %rcx, %r11
    imulq   %rsi, %r11
    leaq    (%rbx,%r11,8), %r15    # &D[k][0]

    xorq    %r8, %r8
    movq    %rsi, %r13
.L2_j_loop:
    cmpq    $4, %r13
    jl      .L2_j_tail
    vmovupd (%r14,%r8,8), %ymm2
    vmovupd (%r15,%r8,8), %ymm3
    vfmadd231pd %ymm1, %ymm3, %ymm2
    vmovupd %ymm2, (%r14,%r8,8)
    addq    $4, %r8
    subq    $4, %r13
    jmp     .L2_j_loop
.L2_j_tail:
    cmpq    $0, %r13
    jle     .L2_k_next
    vmovsd  (%r14,%r8,8), %xmm2
    vmovsd  (%r15,%r8,8), %xmm3
    vfmadd231sd %xmm1, %xmm3, %xmm2
    vmovsd  %xmm2, (%r14,%r8,8)
    incq    %r8
    decq    %r13
    jmp     .L2_j_tail
.L2_k_next:
    incq    %rcx
    jmp     .L2_k_loop

.L2_i_next:
    incq    %r9
    jmp     .L2_i_loop
.L2_done:

    # ---------------------------------------------------------
    # Phase 3: G[i][j] = sum_k E[i][k]*F[k][j]   (ni x nj)*(nj x nl)
    # ---------------------------------------------------------
    movq    40(%rsp), %r10   # G
    movq    88(%rsp), %rax   # E
    movq    64(%rsp), %rbx   # F
    movq    32(%rsp), %rdi   # ni
    movq    24(%rsp), %rdx   # nj (inner dim)
    movq    8(%rsp), %rsi    # nl (cols of G)

    xorq    %r9, %r9
.L3_i_loop:
    cmpq    %rdi, %r9
    jge     .L3_done

    movq    %r9, %r11
    imulq   %rsi, %r11
    leaq    (%r10,%r11,8), %r14   # &G[i][0]

    xorq    %r8, %r8
    movq    %rsi, %rcx
.L3_zero_loop:
    cmpq    $4, %rcx
    jl      .L3_zero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r8,8)
    addq    $4, %r8
    subq    $4, %rcx
    jmp     .L3_zero_loop
.L3_zero_tail:
    cmpq    $0, %rcx
    jle     .L3_zero_done
    movq    $0, (%r14,%r8,8)
    incq    %r8
    decq    %rcx
    jmp     .L3_zero_tail
.L3_zero_done:

    movq    %r9, %r11
    imulq   %rdx, %r11
    leaq    (%rax,%r11,8), %r12    # &E[i][0]

    xorq    %rcx, %rcx
.L3_k_loop:
    cmpq    %rdx, %rcx
    jge     .L3_i_next

    vmovsd  (%r12,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %rcx, %r11
    imulq   %rsi, %r11
    leaq    (%rbx,%r11,8), %r15    # &F[k][0]

    xorq    %r8, %r8
    movq    %rsi, %r13
.L3_j_loop:
    cmpq    $4, %r13
    jl      .L3_j_tail
    vmovupd (%r14,%r8,8), %ymm2
    vmovupd (%r15,%r8,8), %ymm3
    vfmadd231pd %ymm1, %ymm3, %ymm2
    vmovupd %ymm2, (%r14,%r8,8)
    addq    $4, %r8
    subq    $4, %r13
    jmp     .L3_j_loop
.L3_j_tail:
    cmpq    $0, %r13
    jle     .L3_k_next
    vmovsd  (%r14,%r8,8), %xmm2
    vmovsd  (%r15,%r8,8), %xmm3
    vfmadd231sd %xmm1, %xmm3, %xmm2
    vmovsd  %xmm2, (%r14,%r8,8)
    incq    %r8
    decq    %r13
    jmp     .L3_j_tail
.L3_k_next:
    incq    %rcx
    jmp     .L3_k_loop

.L3_i_next:
    incq    %r9
    jmp     .L3_i_loop
.L3_done:

    addq    $96, %rsp   # remove the 12 pushed values (12*8=96)
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm3, .-mm3
