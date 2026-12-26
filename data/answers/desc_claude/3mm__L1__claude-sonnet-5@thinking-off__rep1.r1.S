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
#   [rsp+8]  = A   (at entry, before any pushes)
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
    # Grab stack args BEFORE pushing anything (entry state: rsp+8=A, etc.)
    movq    8(%rsp), %r10       # A
    movq    16(%rsp), %r11      # B

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # 6 pushes = 48 bytes. Entry rsp was 8 mod 16 (due to return addr),
    # so now rsp is 48+8 = 56 mod 16 -> 56 mod 16 = 8. We'll just use
    # explicit stack slots and not rely on alignment for calls (we make no calls).

    # Save ni,nj,nk,nl,nm,E into callee-saved regs
    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %r12          # r12 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r14          # r14 = nl
    movq    %r8,  %r15          # r15 = nm
    movq    %r9,  %rbp          # rbp = E

    # Remaining pointer args (F, C, D, G) are above the return address,
    # which is now at [rsp + 48] (6 pushes * 8 bytes).
    # Original offsets from entry rsp: A=8,B=16,F=24,C=32,D=40,G=48
    # Entry rsp corresponds to current rsp+48 (return addr slot) - 0,
    # i.e. entry_rsp = current_rsp + 48 (since entry_rsp pointed at return addr,
    # and we pushed 48 bytes after reading args but before the 6 pushes... )
    # Actually: at function entry, rsp points at return address.
    # We did NOT push before reading A,B (r10,r11), so entry_rsp was used directly.
    # After 6 pushes, current rsp = entry_rsp - 48.
    # So entry_rsp = current_rsp + 48.
    # F is at entry_rsp+24 = current_rsp+72
    # C is at entry_rsp+32 = current_rsp+80
    # D is at entry_rsp+40 = current_rsp+88
    # G is at entry_rsp+48 = current_rsp+96

    movq    72(%rsp), %r9       # F
    movq    80(%rsp), %rax      # C
    movq    88(%rsp), %rcx      # D
    movq    96(%rsp), %rdx      # G

    # Store all needed pointers into a local stack frame.
    subq    $48, %rsp
    movq    %r10, 0(%rsp)       # A
    movq    %r11, 8(%rsp)       # B
    movq    %r9,  16(%rsp)      # F
    movq    %rax, 24(%rsp)      # C
    movq    %rcx, 32(%rsp)      # D
    movq    %rdx, 40(%rsp)      # G

    # Local stack layout (relative to current rsp):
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
