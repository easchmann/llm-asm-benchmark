# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Args (SysV):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   [rsp+8]  = A
#   [rsp+16] = B
#   [rsp+24] = F
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G
#
# Computes:
#   E = A(ni x nk) * B(nk x nj)
#   F = C(nj x nm) * D(nm x nl)
#   G = E(ni x nj) * F(nj x nl)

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
    push    %r9
    # stack is now 16-byte aligned again after 12 pushes (including rbp..r9)
    # (6 regs + 6 regs = 12 pushes, 12*8=96, plus initial misaligned-by-8 call push => aligned)

    # Load incoming stack args (original rsp + 8*7 before our pushes... compute via saved copy)
    # We'll fetch them now before further stack manipulation, using the original stack pointer.
    # original stack layout at entry (before our pushes):
    #   ret addr at [rsp0+0]
    #   A at [rsp0+8], B at [rsp0+16], F at [rsp0+24], C at [rsp0+32], D at [rsp0+40], G at [rsp0+48]
    # We've pushed 12 registers (96 bytes) after entry, so now:
    #   [rsp+96+8]  = A
    #   [rsp+96+16] = B
    #   [rsp+96+24] = F
    #   [rsp+96+32] = C
    #   [rsp+96+40] = D
    #   [rsp+96+48] = G

    movq    104(%rsp), %r10    # A
    movq    112(%rsp), %r11    # B
    movq    120(%rsp), %r12    # F
    movq    128(%rsp), %r13    # C
    movq    136(%rsp), %r14    # D
    movq    144(%rsp), %r15    # G

    # restore ni,nj,nk,nl,nm,E from our pushed copies (top of stack)
    movq    0(%rsp), %rbx      # r9 (E) pushed last -> at offset 0
    movq    8(%rsp), %rbp      # r8 (nm)
    # we'll just reload named values into fixed callee-saved regs for the whole function:
    #   use: rbx=E, rbp=nm, and we still need ni,nj,nk,nl
    movq    16(%rsp), %rax     # rcx (nl)
    movq    24(%rsp), %rsi_tmp_unused  # placeholder, will fix below

    # The above ad-hoc scheme got complex; redo cleanly below.
    jmp     .Lsetup

.Lsetup:
    # Pop everything back off and restart argument capture cleanly.
    pop     %r9
    pop     %r8
    pop     %rcx
    pop     %rdx
    pop     %rsi
    pop     %rdi
    # Now rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E  (restored to entry state)
    # Stack now has: [rbp-saved area] ... just our original 6 pushes (rbp,rbx,r12,r13,r14,r15)

    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %r12          # r12 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r14          # r14 = nl
    movq    %r8,  %r15          # r15 = nm
    movq    %r9,  %rbp          # rbp = E

    # Now fetch pointer args from stack (above the 6 pushed regs + return addr)
    # Stack layout now: [rsp+0]=saved r15region... after our 6 pushes:
    #   [rsp+0] = saved rbp(original callee rbp? ) -- careful: we pushed rbp,rbx,r12,r13,r14,r15 in that order at entry.
    # entry pushes order: push rbp; push rbx; push r12; push r13; push r14; push r15;
    # so at this point (after popping the extra 6 we added then restoring), stack has just those 6:
    #   [rsp+0]  = r15 (orig)
    #   [rsp+8]  = r14 (orig)
    #   [rsp+16] = r13 (orig)
    #   [rsp+24] = r12 (orig)
    #   [rsp+32] = rbx (orig)
    #   [rsp+40] = rbp (orig)
    #   [rsp+48] = return address
    #   [rsp+56] = A
    #   [rsp+64] = B
    #   [rsp+72] = F
    #   [rsp+80] = C
    #   [rsp+88] = D
    #   [rsp+96] = G

    movq    56(%rsp), %r9       # A
    movq    64(%rsp), %r10      # B
    movq    72(%rsp), %r11      # F  (reuse later)
    # We need more registers; store pointers in xmm/stack as needed. Use r8 is nm already used.
    # Let's push pointers we need beyond available regs onto the stack in fixed slots.

    subq    $48, %rsp
    movq    %r9,  0(%rsp)       # A
    movq    %r10, 8(%rsp)       # B
    movq    %r11, 16(%rsp)      # F
    movq    80+48(%rsp), %r9    # C  (original offset 80 + 48 adjust)
    movq    %r9,  24(%rsp)      # C
    movq    88+48(%rsp), %r9    # D
    movq    %r9,  32(%rsp)      # D
    movq    96+48(%rsp), %r9    # G
    movq    %r9,  40(%rsp)      # G

    # Now local stack layout (relative to current rsp):
    #   [rsp+0]  = A
    #   [rsp+8]  = B
    #   [rsp+16] = F
    #   [rsp+24] = C
    #   [rsp+32] = D
    #   [rsp+40] = G
    #
    # Registers:
    #   rbx = ni, r12 = nj, r13 = nk, r14 = nl, r15 = nm, rbp = E

    # ---- Phase 1: E = A * B  (ni x nk) * (nk x nj) -> ni x nj ----
    movq    0(%rsp), %rax       # A
    movq    8(%rsp), %rcx       # B
    xorq    %r8, %r8            # i = 0
.Lphase1_i:
    cmpq    %rbx, %r8
    jge     .Lphase1_done
    xorq    %r9, %r9            # j = 0
.Lphase1_j:
    cmpq    %r12, %r9
    jge     .Lphase1_inext
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10          # k = 0
.Lphase1_k:
    cmpq    %r13, %r10
    jge     .Lphase1_kdone
    # A[i*nk + k]
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r10, %r11
    vmovsd  (%rax,%r11,8), %xmm1
    # B[k*nj + j]
    movq    %r10, %r11
    imulq   %r12, %r11
    addq    %r9, %r11
    vmovsd  (%rcx,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Lphase1_k
.Lphase1_kdone:
    # E[i*nj + j] = xmm0
    movq    %r8, %r11
    imulq   %r12, %r11
    addq    %r9, %r11
    vmovsd  %xmm0, (%rbp,%r11,8)
    incq    %r9
    jmp     .Lphase1_j
.Lphase1_inext:
    incq    %r8
    jmp     .Lphase1_i
.Lphase1_done:

    # ---- Phase 2: F = C * D  (nj x nm) * (nm x nl) -> nj x nl ----
    movq    24(%rsp), %rax      # C
    movq    32(%rsp), %rcx      # D
    movq    16(%rsp), %rdx      # F
    xorq    %r8, %r8            # i = 0 (row of C / F), range nj
.Lphase2_i:
    cmpq    %r12, %r8
    jge     .Lphase2_done
    xorq    %r9, %r9            # j = 0, range nl
.Lphase2_j:
    cmpq    %r14, %r9
    jge     .Lphase2_inext
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10          # k = 0, range nm
.Lphase2_k:
    cmpq    %r15, %r10
    jge     .Lphase2_kdone
    # C[i*nm + k]
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r10, %r11
    vmovsd  (%rax,%r11,8), %xmm1
    # D[k*nl + j]
    movq    %r10, %r11
    imulq   %r14, %r11
    addq    %r9, %r11
    vmovsd  (%rcx,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Lphase2_k
.Lphase2_kdone:
    # F[i*nl + j] = xmm0
    movq    %r8, %r11
    imulq   %r14, %r11
    addq    %r9, %r11
    vmovsd  %xmm0, (%rdx,%r11,8)
    incq    %r9
    jmp     .Lphase2_j
.Lphase2_inext:
    incq    %r8
    jmp     .Lphase2_i
.Lphase2_done:

    # ---- Phase 3: G = E * F  (ni x nj) * (nj x nl) -> ni x nl ----
    movq    %rbp, %rax          # E
    movq    16(%rsp), %rcx      # F
    movq    40(%rsp), %rdx      # G
    xorq    %r8, %r8            # i = 0, range ni
.Lphase3_i:
    cmpq    %rbx, %r8
    jge     .Lphase3_done
    xorq    %r9, %r9            # j = 0, range nl
.Lphase3_j:
    cmpq    %r14, %r9
    jge     .Lphase3_inext
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10          # k = 0, range nj
.Lphase3_k:
    cmpq    %r12, %r10
    jge     .Lphase3_kdone
    # E[i*nj + k]
    movq    %r8, %r11
    imulq   %r12, %r11
    addq    %r10, %r11
    vmovsd  (%rax,%r11,8), %xmm1
    # F[k*nl + j]
    movq    %r10, %r11
    imulq   %r14, %r11
    addq    %r9, %r11
    vmovsd  (%rcx,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Lphase3_k
.Lphase3_kdone:
    # G[i*nl + j] = xmm0
    movq    %r8, %r11
    imulq   %r14, %r11
    addq    %r9, %r11
    vmovsd  %xmm0, (%rdx,%r11,8)
    incq    %r9
    jmp     .Lphase3_j
.Lphase3_inext:
    incq    %r8
    jmp     .Lphase3_i
.Lphase3_done:

    addq    $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm3, .-mm3
