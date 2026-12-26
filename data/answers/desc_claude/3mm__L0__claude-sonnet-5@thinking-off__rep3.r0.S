# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Arguments (SysV):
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
# (stack args, after return address at rsp+0)

.text
.globl mm3
.type mm3,@function
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    # Now stack layout (top to bottom growing down):
    # after 12 pushes (6 regs + 6 args) = 96 bytes pushed, plus original push of rbp..r15 (4*8=32) then 6 more (48) = 80
    # Let's just track offsets carefully using symbolic constants.
    #
    # Original entry stack (before any push), return address at [rsp+0], args:
    #   A at [rsp+8], B at [rsp+16], F at [rsp+24], C at [rsp+32], D at [rsp+40], G at [rsp+48]
    #
    # We pushed: rbp, rbx, r12, r13, r14, r15 (6 pushes = 48 bytes)
    # then: rdi, rsi, rdx, rcx, r8, r9 (6 pushes = 48 bytes)
    # Total pushed = 96 bytes.
    #
    # So original [rsp_orig + 8] (A) is now at [rsp_new + 96 + 8] = [rsp+104]
    # original [rsp_orig+16] (B) -> [rsp+112]
    # original [rsp_orig+24] (F) -> [rsp+120]
    # original [rsp_orig+32] (C) -> [rsp+128]
    # original [rsp_orig+40] (D) -> [rsp+136]
    # original [rsp_orig+48] (G) -> [rsp+144]

    # Save the 6 register args we pushed (ni,nj,nk,nl,nm,E) at known offsets:
    # [rsp+0] = r9 (E)
    # [rsp+8] = r8 (nm)
    # [rsp+16] = rcx (nl)
    # [rsp+24] = rdx (nk)
    # [rsp+32] = rsi (nj)
    # [rsp+40] = rdi (ni)

    movq %rsp, %rbp   # use rbp as fixed base pointer to our frame (after pushes)

    # Load all needed values into registers/memory-friendly locals
    movq 40(%rbp), %r10   # ni
    movq 32(%rbp), %r11   # nj
    movq 24(%rbp), %r12   # nk
    movq 16(%rbp), %r13   # nl
    movq 8(%rbp), %r14    # nm
    movq 0(%rbp), %r15    # E

    movq 104(%rbp), %rax  # A
    movq 112(%rbp), %rbx  # B
    movq 120(%rbp), %rcx  # F
    movq 128(%rbp), %rdx  # C
    movq 136(%rbp), %rsi  # D
    movq 144(%rbp), %rdi  # G

    # Now store these into stack slots below rbp (new area) for later reuse,
    # since we need many registers for loops. Allocate 96 bytes scratch.
    sub $96, %rsp
    # scratch layout (relative to rbp, since rbp fixed and rsp moved below it):
    # rbp-8  = ni
    # rbp-16 = nj
    # rbp-24 = nk
    # rbp-32 = nl
    # rbp-40 = nm
    # rbp-48 = E
    # rbp-56 = A
    # rbp-64 = B
    # rbp-72 = F
    # rbp-80 = C
    # rbp-88 = D
    # rbp-96 = G
    movq %r10, -8(%rbp)
    movq %r11, -16(%rbp)
    movq %r12, -24(%rbp)
    movq %r13, -32(%rbp)
    movq %r14, -40(%rbp)
    movq %r15, -48(%rbp)
    movq %rax, -56(%rbp)
    movq %rbx, -64(%rbp)
    movq %rcx, -72(%rbp)
    movq %rdx, -80(%rbp)
    movq %rsi, -88(%rbp)
    movq %rdi, -96(%rbp)

    # ---------------------------------------------------------------
    # Stage 1: E = A (ni x nk) * B (nk x nj)
    # ---------------------------------------------------------------
    movq -8(%rbp), %r10      # ni
    movq -16(%rbp), %r11     # nj
    movq -24(%rbp), %r12     # nk
    movq -56(%rbp), %r13     # A
    movq -64(%rbp), %r14     # B
    movq -48(%rbp), %r15     # E

    xorq %rbx, %rbx          # i = 0
stage1_i_loop:
    cmpq %r10, %rbx
    jge stage1_i_done

    xorq %rcx, %rcx          # j = 0
stage1_j_loop:
    cmpq %r11, %rcx
    jge stage1_j_done

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0.0

    xorq %rdx, %rdx          # k = 0
stage1_k_loop:
    cmpq %r12, %rdx
    jge stage1_k_done

    # A[i*nk + k]
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    movsd (%r13,%rax,8), %xmm1

    # B[k*nj + j]
    movq %rdx, %rsi
    imulq %r11, %rsi
    addq %rcx, %rsi
    movsd (%r14,%rsi,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp stage1_k_loop
stage1_k_done:
    # E[i*nj + j] = acc
    movq %rbx, %rax
    imulq %r11, %rax
    addq %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)

    incq %rcx
    jmp stage1_j_loop
stage1_j_done:
    incq %rbx
    jmp stage1_i_loop
stage1_i_done:

    # ---------------------------------------------------------------
    # Stage 2: F = C (nj x nm) * D (nm x nl)
    # ---------------------------------------------------------------
    movq -16(%rbp), %r10     # nj
    movq -32(%rbp), %r11     # nl
    movq -40(%rbp), %r12     # nm
    movq -80(%rbp), %r13     # C
    movq -88(%rbp), %r14     # D
    movq -72(%rbp), %r15     # F

    xorq %rbx, %rbx          # i = 0
stage2_i_loop:
    cmpq %r10, %rbx
    jge stage2_i_done

    xorq %rcx, %rcx          # j = 0
stage2_j_loop:
    cmpq %r11, %rcx
    jge stage2_j_done

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0.0

    xorq %rdx, %rdx          # k = 0
stage2_k_loop:
    cmpq %r12, %rdx
    jge stage2_k_done

    # C[i*nm + k]
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    movsd (%r13,%rax,8), %xmm1

    # D[k*nl + j]
    movq %rdx, %rsi
    imulq %r11, %rsi
    addq %rcx, %rsi
    movsd (%r14,%rsi,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp stage2_k_loop
stage2_k_done:
    # F[i*nl + j] = acc
    movq %rbx, %rax
    imulq %r11, %rax
    addq %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)

    incq %rcx
    jmp stage2_j_loop
stage2_j_done:
    incq %rbx
    jmp stage2_i_loop
stage2_i_done:

    # ---------------------------------------------------------------
    # Stage 3: G = E (ni x nj) * F (nj x nl)
    # ---------------------------------------------------------------
    movq -8(%rbp), %r10      # ni
    movq -32(%rbp), %r11     # nl
    movq -16(%rbp), %r12     # nj
    movq -48(%rbp), %r13     # E
    movq -72(%rbp), %r14     # F
    movq -96(%rbp), %r15     # G

    xorq %rbx, %rbx          # i = 0
stage3_i_loop:
    cmpq %r10, %rbx
    jge stage3_i_done

    xorq %rcx, %rcx          # j = 0
stage3_j_loop:
    cmpq %r11, %rcx
    jge stage3_j_done

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0.0

    xorq %rdx, %rdx          # k = 0
stage3_k_loop:
    cmpq %r12, %rdx
    jge stage3_k_done

    # E[i*nj + k]
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    movsd (%r13,%rax,8), %xmm1

    # F[k*nl + j]
    movq %rdx, %rsi
    imulq %r11, %rsi
    addq %rcx, %rsi
    movsd (%r14,%rsi,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rdx
    jmp stage3_k_loop
stage3_k_done:
    # G[i*nl + j] = acc
    movq %rbx, %rax
    imulq %r11, %rax
    addq %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)

    incq %rcx
    jmp stage3_j_loop
stage3_j_done:
    incq %rbx
    jmp stage3_i_loop
stage3_i_done:

    # Epilogue: restore stack and registers
    add $96, %rsp
    add $48, %rsp   # pop the 6 pushed arg registers (rdi,rsi,rdx,rcx,r8,r9)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mm3,.-mm3
